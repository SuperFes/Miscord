//! Reading aloud with the system's voices where the core speaks (Linux,
//! Windows), and which rooms' messages are read; see
//! [`miscord_core::speech`] and [`miscord_core::read_aloud`].

use flutter_rust_bridge::frb;

use crate::api::client::{RUNTIME, on_runtime};
use crate::api::types::DownloadProgress;
use crate::frb_generated::StreamSink;

/// A voice to read aloud with.
pub struct SpeechVoice {
    pub id: String,
    pub name: String,
    pub language: String,
}

/// A message to read aloud, as it arrives.
pub struct SpokenMessage {
    pub room_id: String,
    pub event_id: String,
    pub sender_id: String,
    pub sender_name: String,
    pub body: String,
    pub room_name: Option<String>,
    pub is_direct: bool,
    /// Sent with `/tts`.
    pub tts: bool,
}

impl From<miscord_core::read_aloud::Spoken> for SpokenMessage {
    fn from(s: miscord_core::read_aloud::Spoken) -> Self {
        Self {
            room_id: s.room_id,
            event_id: s.event_id,
            sender_id: s.sender_id,
            sender_name: s.sender_name,
            body: s.body,
            room_name: s.room_name,
            is_direct: s.is_direct,
            tts: s.tts,
        }
    }
}

/// Whether the core has voices to speak with here.
pub async fn speech_available() -> bool {
    on_runtime(miscord_core::speech::available()).await
}

/// The voices for `language` ("en"), or all of them.
pub async fn speech_voices(language: Option<String>) -> Vec<SpeechVoice> {
    on_runtime(miscord_core::speech::voices(language))
        .await
        .into_iter()
        .map(|v| SpeechVoice { id: v.id, name: v.name, language: v.language })
        .collect()
}

/// Says `text` after what's being said; 1 is the voice's own `rate`.
pub async fn speak(text: String, voice: Option<String>, rate: f32) -> bool {
    on_runtime(miscord_core::speech::speak(text, voice, rate)).await
}

/// Stops reading aloud, and drops what was waiting.
pub async fn stop_speaking() {
    on_runtime(miscord_core::speech::stop()).await
}

/// Reads these rooms' new messages aloud (of every account), and no
/// others' but `/tts` ones.
pub fn set_read_aloud_rooms(room_ids: Vec<String>) {
    miscord_core::read_aloud::set_rooms(room_ids);
}

/// A Piper voice that can be fetched to read aloud with (Linux, Sailfish).
pub struct PiperVoice {
    pub key: String,
    pub name: String,
    pub language: String,
    pub licence: String,
    /// What fetching it takes.
    pub bytes: u64,
    /// It's here; [`SpeechVoice::id`] is `piper:` and its key.
    pub installed: bool,
}

/// Whether Piper's voices are offered here.
#[frb(sync)]
pub fn piper_supported() -> bool {
    miscord_core::piper::SUPPORTED
}

/// The Piper voices there are to fetch, and whether each is here.
#[frb(sync)]
pub fn piper_voices() -> Vec<PiperVoice> {
    miscord_core::piper::VOICES
        .iter()
        .map(|v| PiperVoice {
            key: v.key.into(),
            name: v.name.into(),
            language: v.language.into(),
            licence: v.licence.into(),
            bytes: v.bytes(),
            installed: miscord_core::piper::have(v),
        })
        .collect()
}

/// Fetches a Piper voice, its progress as a download's; `done` once it's
/// here and checked.
pub fn fetch_piper_voice(key: String, sink: StreamSink<DownloadProgress>) {
    RUNTIME.spawn(async move {
        let Some(voice) = miscord_core::piper::voice(&key) else {
            let _ = sink.add_error(anyhow::anyhow!("no such voice"));
            return;
        };
        let report = |received, total| {
            let _ = sink.add(DownloadProgress { received, total: Some(total), done: false });
        };
        match miscord_core::piper::fetch(voice, report).await {
            Ok(()) => {
                let _ = sink.add(DownloadProgress { received: 0, total: None, done: true });
            }
            Err(e) => {
                let _ = sink.add_error(anyhow::anyhow!(e));
            }
        }
    });
}

/// Deletes a Piper voice from this device.
pub fn forget_piper_voice(key: String) -> anyhow::Result<()> {
    if let Some(voice) = miscord_core::piper::voice(&key) {
        miscord_core::piper::stop_if_linux();
        miscord_core::piper::forget(voice)?;
    }
    Ok(())
}
