//! The homeserver's limits, said as the server's own: how big an upload may
//! be (the spec's `m.upload.size`), how long a message (an event is at most
//! 65,536 bytes, the spec's limit), and how sharp a stream, which the spec
//! doesn't cover: a server says that as `com.miscord.limits` in its client
//! well-known (the box's `STREAM_MAX`).

use matrix_sdk::Client;
use matrix_sdk::ruma::events::room::message::RoomMessageEventContent;
use serde_json::Value;

use crate::compose::Draft;

/// The most an event may be, in bytes, by the spec.
pub const EVENT_MAX: usize = 65_536;

/// Room kept in an event for what isn't the message: its IDs, hashes,
/// signatures and what the server adds.
const ENVELOPE: usize = 2_048;

/// What an encrypted message's ciphertext wraps besides its content (its
/// type and room) and what the encrypted event carries beside it (its
/// session, sender key and device).
const ENCRYPTED_EXTRA: usize = 512;

/// A sharpest stream: its height in lines and frames a second.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub struct StreamMax {
    pub height: u32,
    pub fps: u32,
}

/// What the homeserver allows. Unknown limits are none.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub struct Limits {
    /// The biggest upload, in bytes.
    pub upload: Option<u64>,
    /// The biggest message, in bytes, envelope and all.
    pub message: u64,
    pub stream: Option<StreamMax>,
}

/// The homeserver's limits, as it says them.
pub async fn fetch(client: &Client) -> Limits {
    let upload = client.load_or_fetch_max_upload_size().await.ok().map(u64::from);
    let stream =
        crate::calls::from_well_known(client, |json| stream_in(json).map(|s| format!("{}p{}", s.height, s.fps)))
            .await
            .and_then(|s| {
                let (height, fps) = s.split_once('p')?;
                Some(StreamMax { height: height.parse().ok()?, fps: fps.parse().ok()? })
            });
    Limits { upload, message: EVENT_MAX as u64, stream }
}

/// The sharpest stream a client well-known allows, if it says.
fn stream_in(json: &Value) -> Option<StreamMax> {
    let stream = json.get("com.miscord.limits")?.get("stream")?;
    let number = |key: &str| stream.get(key)?.as_u64().filter(|&n| n > 0).and_then(|n| u32::try_from(n).ok());
    Some(StreamMax { height: number("height")?, fps: number("fps")? })
}

/// How many bytes `text`, sent as a message, would be over the limit; 0
/// when it fits. Measured as it'd go: formatted as the composer formats it
/// and, in an encrypted room, as ciphertext (base64, a third bigger).
pub fn message_over(text: &str, encrypted: bool) -> u64 {
    let (message, mentions) = Draft::from(text).message();
    let content = RoomMessageEventContent::new(message).add_mentions(mentions);
    let plain = serde_json::to_vec(&content).map_or(0, |json| json.len());
    let size = if encrypted { (plain + ENCRYPTED_EXTRA).div_ceil(3) * 4 } else { plain } + ENVELOPE;
    size.saturating_sub(EVENT_MAX) as u64
}

#[cfg(test)]
mod tests {
    use super::*;
    use serde_json::json;

    #[test]
    fn messages_fit_till_the_events_limit() {
        assert_eq!(message_over("hello", false), 0);
        assert_eq!(message_over(&"a".repeat(60_000), false), 0);
        assert!(message_over(&"a".repeat(70_000), false) > 0);
        // Ciphertext is a third bigger, so less fits.
        assert_eq!(message_over(&"a".repeat(45_000), true), 0);
        assert!(message_over(&"a".repeat(50_000), true) > 0);
        // Formatting goes out twice, as text and as HTML.
        assert!(message_over(&"**b** ".repeat(8_000), false) > 0);
        let over = message_over(&"a".repeat(70_000), false);
        assert_eq!(message_over(&"a".repeat(70_100), false), over + 100);
    }

    #[test]
    fn the_sharpest_stream_comes_from_the_well_known() {
        let known = json!({ "com.miscord.limits": { "stream": { "height": 1080, "fps": 60 } } });
        assert_eq!(stream_in(&known), Some(StreamMax { height: 1080, fps: 60 }));
        assert_eq!(stream_in(&json!({})), None);
        assert_eq!(stream_in(&json!({ "com.miscord.limits": { "stream": { "height": 0, "fps": 60 } } })), None);
        assert_eq!(stream_in(&json!({ "com.miscord.limits": { "stream": { "height": "1080" } } })), None);
    }
}
