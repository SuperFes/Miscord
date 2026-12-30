//! Reading aloud with the system's voices where the core speaks (Linux,
//! Windows), and which rooms' messages are read; see
//! [`miscord_core::speech`] and [`miscord_core::read_aloud`].

use crate::api::client::on_runtime;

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
