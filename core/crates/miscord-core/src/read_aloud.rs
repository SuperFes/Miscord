//! Messages to be read aloud as they arrive: those in the channels and DMs
//! the app is reading aloud ([`set_rooms`]), and those sent with `/tts`
//! ([`crate::compose::TTS`]) anywhere, which the app reads where it lets
//! them be. Speaking them is [`crate::speech`]'s.

use std::collections::HashSet;
use std::sync::{LazyLock, Mutex};

/// A message to read aloud.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct Spoken {
    pub room_id: String,
    pub event_id: String,
    pub sender_id: String,
    pub sender_name: String,
    /// Plain text: the message, or what happened ("Sent an image").
    pub body: String,
    pub room_name: Option<String>,
    pub is_direct: bool,
    /// Sent with `/tts`.
    pub tts: bool,
}

/// The rooms being read aloud, of every account.
static ROOMS: LazyLock<Mutex<HashSet<String>>> = LazyLock::new(Default::default);

/// Reads these rooms' new messages aloud, and no others' but `/tts` ones.
pub fn set_rooms(rooms: impl IntoIterator<Item = String>) {
    *ROOMS.lock().unwrap() = rooms.into_iter().collect();
}

pub fn reading(room_id: &str) -> bool {
    ROOMS.lock().unwrap().contains(room_id)
}

/// Whether a message's content asks to be read aloud.
pub fn is_tts(content: &serde_json::Value) -> bool {
    content[crate::compose::TTS] == true
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn rooms_are_replaced() {
        set_rooms(["!a:x".to_owned(), "!b:x".to_owned()]);
        assert!(reading("!a:x"));
        set_rooms(["!b:x".to_owned()]);
        assert!(!reading("!a:x"));
        assert!(reading("!b:x"));
        set_rooms([]);
    }

    #[test]
    fn tts_is_our_field() {
        assert!(is_tts(&serde_json::json!({"body": "hi", "com.miscord.tts": true})));
        assert!(!is_tts(&serde_json::json!({"body": "hi", "com.miscord.tts": "yes"})));
        assert!(!is_tts(&serde_json::json!({"body": "hi"})));
    }
}
