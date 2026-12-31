//! Speaking text with the system's voices, where the core does it: on
//! Linux through speech-dispatcher (started if it isn't running), and on
//! Windows with its own voices (those of Settings → Time & language →
//! Speech). Android, macOS and iOS speak from the app. Nothing leaves the
//! device.
//!
//! What's said goes in a queue; [`stop`] empties it and cuts off what's
//! being said.

/// A voice to speak with.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct Voice {
    /// What [`speak`] is told to use it.
    pub id: String,
    pub name: String,
    /// A BCP 47 tag ("en-US") where the system says one, or its own word.
    pub language: String,
}

/// How fast to speak: 1 as the voice does, 0.5 half as fast, 2 twice.
pub const RATES: std::ops::RangeInclusive<f32> = 0.5..=2.0;

/// Whether there's anything to speak with.
pub async fn available() -> bool {
    // Piper's voices can be fetched, if none's here yet.
    #[cfg(target_os = "linux")]
    return crate::piper::SUPPORTED || tokio::task::spawn_blocking(ssip::available).await.unwrap_or(false);
    #[cfg(windows)]
    return tokio::task::spawn_blocking(|| !win::voices().is_empty()).await.unwrap_or(false);
    #[cfg(not(any(target_os = "linux", windows)))]
    false
}

/// The voices there are for `language` (its first part: "en" for "en-GB"),
/// or all of them, sorted by language and name.
pub async fn voices(language: Option<String>) -> Vec<Voice> {
    #[cfg(target_os = "linux")]
    let mut found = tokio::task::spawn_blocking(ssip::voices).await.unwrap_or_default();
    #[cfg(windows)]
    let mut found = tokio::task::spawn_blocking(win::voices).await.unwrap_or_default();
    #[cfg(not(any(target_os = "linux", windows)))]
    let mut found: Vec<Voice> = Vec::new();
    found.extend(crate::piper::installed().into_iter().map(|v| Voice {
        id: format!("{}{}", crate::piper::ID_PREFIX, v.key),
        name: format!("{} (Piper)", v.name),
        language: v.language.into(),
    }));
    found.sort_by(|a, b| a.language.cmp(&b.language).then_with(|| a.name.cmp(&b.name)));
    found.dedup_by(|a, b| a.id == b.id);
    if let Some(language) = language {
        found.retain(|v| speaks(v, &language));
    }
    found
}

/// Whether `voice` speaks `language`, by their first parts.
fn speaks(voice: &Voice, language: &str) -> bool {
    let first = |tag: &str| tag.split(['-', '_']).next().unwrap_or("").to_ascii_lowercase();
    first(&voice.language) == first(language)
}

/// Says `text` after what's being said, with `voice` (a [`Voice::id`]) or
/// the system's own, at `rate` (see [`RATES`]). Whether it was taken.
/// With none picked and no system voice, a Piper voice that's here.
pub async fn speak(text: String, voice: Option<String>, rate: f32) -> bool {
    let rate = rate.clamp(*RATES.start(), *RATES.end());
    if text.trim().is_empty() {
        return false;
    }
    #[cfg(target_os = "linux")]
    {
        let piper = voice.as_deref().and_then(|v| v.strip_prefix(crate::piper::ID_PREFIX)).and_then(crate::piper::voice);
        if let Some(piper) = piper {
            return crate::piper::speak(piper, text, rate);
        }
        let system = tokio::task::spawn_blocking({
            let (text, voice) = (text.clone(), voice.clone());
            move || ssip::speak(&text, voice.as_deref(), rate)
        })
        .await
        .unwrap_or(false);
        if system {
            return true;
        }
        match crate::piper::installed().first() {
            Some(piper) if voice.is_none() => crate::piper::speak(piper, text, rate),
            _ => false,
        }
    }
    #[cfg(windows)]
    return win::speak(text, voice, rate);
    #[cfg(not(any(target_os = "linux", windows)))]
    {
        let _ = (voice, rate);
        false
    }
}

/// Stops speaking, and forgets what was waiting to be said.
pub async fn stop() {
    #[cfg(target_os = "linux")]
    crate::piper::stop();
    #[cfg(target_os = "linux")]
    let _ = tokio::task::spawn_blocking(ssip::stop).await;
    #[cfg(windows)]
    win::stop();
}

/// speech-dispatcher's rate (-100 to 100, 0 as the voice speaks) for ours:
/// 0.5 is its slowest and 2 its fastest.
#[cfg_attr(not(target_os = "linux"), allow(dead_code))]
fn ssip_rate(rate: f32) -> i32 {
    let r = if rate >= 1.0 { (rate - 1.0) * 100.0 } else { (rate - 1.0) * 200.0 };
    (r.round() as i32).clamp(-100, 100)
}

/// `text` as SSIP sends it after `SPEAK`: CRLF lines, one starting with a
/// dot doubled, then a dot alone.
#[cfg_attr(not(target_os = "linux"), allow(dead_code))]
fn ssip_body(text: &str) -> String {
    let mut body = String::new();
    for line in text.lines() {
        if line.starts_with('.') {
            body.push('.');
        }
        body.push_str(line);
        body.push_str("\r\n");
    }
    body.push_str(".\r\n");
    body
}

/// A line of speech-dispatcher's voice list: name, language, variant.
#[cfg_attr(not(target_os = "linux"), allow(dead_code))]
fn ssip_voice(line: &str) -> Option<Voice> {
    let mut parts = line.split('\t');
    let name = parts.next()?.trim();
    let language = parts.next().unwrap_or("").trim();
    if name.is_empty() {
        return None;
    }
    Some(Voice { id: name.to_owned(), name: name.to_owned(), language: language.to_owned() })
}

#[cfg(target_os = "linux")]
mod ssip {
    //! speech-dispatcher's protocol (SSIP) over its socket: lines of text,
    //! each answer a code and words, those before the last with a `-`.

    use std::io::{BufRead, BufReader, Write};
    use std::os::unix::net::UnixStream;
    use std::path::PathBuf;
    use std::sync::Mutex;
    use std::time::Duration;

    use tracing::debug;

    use super::Voice;

    struct Conn {
        writer: UnixStream,
        reader: BufReader<UnixStream>,
    }

    static CONN: Mutex<Option<Conn>> = Mutex::new(None);

    fn socket() -> Option<PathBuf> {
        if let Ok(address) = std::env::var("SPEECHD_ADDRESS")
            && let Some(path) = address.strip_prefix("unix_socket:")
        {
            return Some(path.into());
        }
        let runtime = std::env::var_os("XDG_RUNTIME_DIR")?;
        Some(PathBuf::from(runtime).join("speech-dispatcher/speechd.sock"))
    }

    fn open(path: &PathBuf) -> std::io::Result<Conn> {
        let stream = UnixStream::connect(path)?;
        stream.set_read_timeout(Some(Duration::from_secs(3)))?;
        stream.set_write_timeout(Some(Duration::from_secs(3)))?;
        let mut conn = Conn { writer: stream.try_clone()?, reader: BufReader::new(stream) };
        conn.command("SET SELF CLIENT_NAME user:miscord:read_aloud")?;
        // Queued after one another, not cut off by the next.
        conn.command("SET SELF PRIORITY message")?;
        Ok(conn)
    }

    /// Connects, starting speech-dispatcher as its own library would if
    /// it isn't running.
    fn connect() -> Option<Conn> {
        let path = socket()?;
        if let Ok(conn) = open(&path) {
            return Some(conn);
        }
        let spawned = std::process::Command::new("speech-dispatcher")
            .arg("--spawn")
            .stdin(std::process::Stdio::null())
            .stdout(std::process::Stdio::null())
            .stderr(std::process::Stdio::null())
            .status();
        if spawned.is_err() {
            return None;
        }
        for _ in 0..20 {
            if let Ok(conn) = open(&path) {
                return Some(conn);
            }
            std::thread::sleep(Duration::from_millis(100));
        }
        None
    }

    impl Conn {
        fn send(&mut self, text: &str) -> std::io::Result<(u16, Vec<String>)> {
            self.writer.write_all(text.as_bytes())?;
            self.writer.flush()?;
            let mut lines = Vec::new();
            loop {
                let mut line = String::new();
                if self.reader.read_line(&mut line)? == 0 {
                    return Err(std::io::ErrorKind::UnexpectedEof.into());
                }
                let line = line.trim_end_matches(['\r', '\n']);
                let code = line.get(..3).and_then(|c| c.parse::<u16>().ok());
                let Some(code) = code else {
                    return Err(std::io::ErrorKind::InvalidData.into());
                };
                match line.as_bytes().get(3) {
                    Some(b'-') => lines.push(line[4..].to_owned()),
                    _ => return Ok((code, lines)),
                }
            }
        }

        fn command(&mut self, line: &str) -> std::io::Result<(u16, Vec<String>)> {
            self.send(&format!("{line}\r\n"))
        }
    }

    /// `f` with a connection, made again once if the last one broke.
    fn with<T>(f: impl Fn(&mut Conn) -> std::io::Result<T>) -> Option<T> {
        let mut held = CONN.lock().unwrap();
        for _ in 0..2 {
            if held.is_none() {
                *held = Some(connect()?);
            }
            match f(held.as_mut().expect("connected")) {
                Ok(t) => return Some(t),
                Err(e) => {
                    debug!("speech-dispatcher: {e}");
                    *held = None;
                }
            }
        }
        None
    }

    pub fn available() -> bool {
        with(|_| Ok(())).is_some()
    }

    pub fn voices() -> Vec<Voice> {
        with(|c| c.command("LIST SYNTHESIS_VOICES"))
            .filter(|(code, _)| *code < 300)
            .map(|(_, lines)| lines.iter().filter_map(|l| super::ssip_voice(l)).collect())
            .unwrap_or_default()
    }

    pub fn speak(text: &str, voice: Option<&str>, rate: f32) -> bool {
        with(|c| {
            if let Some(voice) = voice.filter(|v| !v.contains(['\r', '\n'])) {
                c.command(&format!("SET SELF SYNTHESIS_VOICE {voice}"))?;
            }
            c.command(&format!("SET SELF RATE {}", super::ssip_rate(rate)))?;
            let (code, _) = c.command("SPEAK")?;
            if code != 230 {
                return Ok(false);
            }
            let (code, _) = c.send(&super::ssip_body(text))?;
            Ok(code < 300)
        })
        .unwrap_or(false)
    }

    pub fn stop() {
        // Only if connected: there's nothing to stop otherwise.
        let mut held = CONN.lock().unwrap();
        if let Some(conn) = held.as_mut()
            && conn.command("CANCEL SELF").is_err()
        {
            *held = None;
        }
    }
}

#[cfg(windows)]
mod win {
    //! Windows' speech synthesizer, played on a thread of its own with a
    //! media player, one thing said after another.

    use std::collections::VecDeque;
    use std::sync::mpsc::{Sender, channel};
    use std::sync::{Mutex, OnceLock};

    use tracing::debug;
    use windows::Media::Core::MediaSource;
    use windows::Media::Playback::MediaPlayer;
    use windows::Media::SpeechSynthesis::SpeechSynthesizer;
    use windows::Win32::System::Com::{COINIT_MULTITHREADED, CoInitializeEx};
    use windows::core::HSTRING;

    use super::Voice;

    enum Job {
        Say { text: String, voice: Option<String>, rate: f32 },
        Stop,
        Ended,
    }

    static JOBS: OnceLock<Mutex<Sender<Job>>> = OnceLock::new();

    pub fn voices() -> Vec<Voice> {
        unsafe {
            let _ = CoInitializeEx(None, COINIT_MULTITHREADED);
        }
        let Ok(all) = SpeechSynthesizer::AllVoices() else { return Vec::new() };
        all.into_iter()
            .filter_map(|v| {
                Some(Voice {
                    id: v.Id().ok()?.to_string(),
                    name: v.DisplayName().ok()?.to_string(),
                    language: v.Language().ok()?.to_string(),
                })
            })
            .collect()
    }

    fn jobs() -> Sender<Job> {
        JOBS.get_or_init(|| {
            let (tx, rx) = channel();
            let ended = tx.clone();
            std::thread::Builder::new()
                .name("speech".into())
                .spawn(move || {
                    unsafe {
                        let _ = CoInitializeEx(None, COINIT_MULTITHREADED);
                    }
                    let mut player = Player::new(ended);
                    while let Ok(job) = rx.recv() {
                        player.take(job);
                    }
                })
                .expect("a thread to speak on");
            Mutex::new(tx)
        })
        .lock()
        .unwrap()
        .clone()
    }

    pub fn speak(text: String, voice: Option<String>, rate: f32) -> bool {
        jobs().send(Job::Say { text, voice, rate }).is_ok()
    }

    pub fn stop() {
        if JOBS.get().is_some() {
            let _ = jobs().send(Job::Stop);
        }
    }

    struct Player {
        parts: Option<(SpeechSynthesizer, MediaPlayer)>,
        waiting: VecDeque<(String, Option<String>, f32)>,
        playing: bool,
    }

    impl Player {
        fn new(ended: Sender<Job>) -> Self {
            let parts = (|| -> windows::core::Result<_> {
                let synth = SpeechSynthesizer::new()?;
                let player = MediaPlayer::new()?;
                let done = Mutex::new(ended.clone());
                player.MediaEnded(&windows::Foundation::TypedEventHandler::new(move |_, _| {
                    let _ = done.lock().unwrap().send(Job::Ended);
                    Ok(())
                }))?;
                let failed = Mutex::new(ended);
                player.MediaFailed(&windows::Foundation::TypedEventHandler::new(move |_, _| {
                    let _ = failed.lock().unwrap().send(Job::Ended);
                    Ok(())
                }))?;
                Ok((synth, player))
            })();
            if let Err(e) = &parts {
                debug!("speech: no synthesizer: {e}");
            }
            Self { parts: parts.ok(), waiting: VecDeque::new(), playing: false }
        }

        fn take(&mut self, job: Job) {
            match job {
                Job::Say { text, voice, rate } => {
                    self.waiting.push_back((text, voice, rate));
                    if !self.playing {
                        self.next();
                    }
                }
                Job::Stop => {
                    self.waiting.clear();
                    if let Some((_, player)) = &self.parts {
                        let _ = player.Pause();
                    }
                    self.playing = false;
                }
                Job::Ended => {
                    self.playing = false;
                    self.next();
                }
            }
        }

        fn next(&mut self) {
            let Some((synth, player)) = &self.parts else {
                self.waiting.clear();
                return;
            };
            while let Some((text, voice, rate)) = self.waiting.pop_front() {
                let said = (|| -> windows::core::Result<()> {
                    if let Some(voice) = &voice
                        && let Some(found) = SpeechSynthesizer::AllVoices()?
                            .into_iter()
                            .find(|v| v.Id().is_ok_and(|id| id.to_string() == *voice))
                    {
                        synth.SetVoice(&found)?;
                    }
                    synth.Options()?.SetSpeakingRate(rate as f64)?;
                    let stream = synth.SynthesizeTextToStreamAsync(&HSTRING::from(text.as_str()))?.join()?;
                    let source = MediaSource::CreateFromStream(&stream, &stream.ContentType()?)?;
                    player.SetSource(&source)?;
                    player.Play()
                })();
                match said {
                    Ok(()) => {
                        self.playing = true;
                        return;
                    }
                    Err(e) => debug!("speech: couldn't say it: {e}"),
                }
            }
        }
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn rates_map_onto_speech_dispatchers() {
        assert_eq!(ssip_rate(1.0), 0);
        assert_eq!(ssip_rate(0.5), -100);
        assert_eq!(ssip_rate(2.0), 100);
        assert_eq!(ssip_rate(1.5), 50);
        assert_eq!(ssip_rate(0.75), -50);
    }

    #[test]
    fn a_body_ends_with_a_dot_and_escapes_its_own() {
        assert_eq!(ssip_body("hi\n.there\nyou"), "hi\r\n..there\r\nyou\r\n.\r\n");
        assert_eq!(ssip_body("."), "..\r\n.\r\n");
    }

    #[test]
    fn voices_are_picked_by_language() {
        let voice = |language: &str| Voice { id: "v".into(), name: "v".into(), language: language.into() };
        assert!(speaks(&voice("en-US"), "en"));
        assert!(speaks(&voice("en"), "en_GB"));
        assert!(speaks(&voice("EN-gb"), "en-US"));
        assert!(!speaks(&voice("eo"), "en"));
    }

    #[test]
    fn voice_lines_are_read() {
        assert_eq!(
            ssip_voice("English (America)\ten-US\tnone"),
            Some(Voice { id: "English (America)".into(), name: "English (America)".into(), language: "en-US".into() })
        );
        assert_eq!(ssip_voice(""), None);
    }
}
