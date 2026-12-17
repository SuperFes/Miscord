//! Drawing in a call: everyone can point and draw over a shared screen,
//! the marks fading after a few seconds, or on a board someone opens, blank
//! or on a picture they set, where the marks stay until it's cleared.
//!
//! What's drawn goes as LiveKit data messages on [`TOPIC`] and a board's
//! picture as a byte stream on [`PICTURE_TOPIC`], both encrypted with the
//! call's keys when the call is (LiveKit's data channel encryption, on with
//! the media's), and only to those in the call: nothing's kept anywhere.
//! Points are fractions of what's drawn on, 0 to 1 across and down, so
//! they land in the same place however big each of us shows it.

use std::sync::Arc;

use livekit::DataPacket;
use livekit::data_stream::api::{SendByteOptions, StreamReader};
use livekit::prelude::{ParticipantIdentity, RoomEvent};
use serde::{Deserialize, Serialize};
use tokio::sync::{broadcast, mpsc};

use crate::calls::Call;
use crate::session::{Error, Result};

/// The data messages' topic.
pub const TOPIC: &str = "com.miscord.ink";

/// A board's picture's byte streams' topic.
pub const PICTURE_TOPIC: &str = "com.miscord.ink.picture";

/// The most points one message carries; a longer stroke goes in several.
pub const MOST_POINTS: usize = 256;

/// The biggest board picture taken.
pub const MOST_PICTURE: usize = 8 * 1024 * 1024;

/// One message about drawing.
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize)]
#[serde(tag = "t", rename_all = "snake_case")]
pub enum Ink {
    /// Points added to stroke `id` of the sender's (or of `by`'s, when a
    /// board's owner passes on what's on it to someone who's just come),
    /// on `on`: `screen:<identity>` for someone's shared screen,
    /// `board:<identity>` for someone's board. The first of a stroke's
    /// starts it; `end` says it's finished.
    Stroke {
        on: String,
        id: u32,
        /// ARGB.
        #[serde(rename = "c")]
        color: u32,
        /// The line's width, as a fraction of what's drawn on's width.
        #[serde(rename = "w")]
        width: f32,
        #[serde(rename = "p")]
        points: Vec<[f32; 2]>,
        #[serde(default, skip_serializing_if = "std::ops::Not::not")]
        end: bool,
        #[serde(default, skip_serializing_if = "Option::is_none")]
        by: Option<String>,
    },
    /// Where the sender points on `on`, or that they've stopped.
    Pointer { on: String, at: Option<[f32; 2]> },
    /// The sender's strokes on `on` gone; all of them, from a board's owner.
    Clear { on: String },
    /// The sender's board, opened (or its background changed) or closed.
    Board {
        open: bool,
        #[serde(default, skip_serializing_if = "Option::is_none")]
        background: Option<Background>,
    },
}

/// What a board's drawn on.
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize)]
#[serde(rename_all = "snake_case")]
pub enum Background {
    /// A plain colour, ARGB.
    Color(u32),
    /// A picture, sent as a byte stream named this.
    Picture(String),
}

fn fraction(v: f32) -> f32 {
    if v.is_finite() { v.clamp(0.0, 1.0) } else { 0.0 }
}

impl Ink {
    pub fn encode(&self) -> Vec<u8> {
        serde_json::to_vec(self).unwrap_or_default()
    }

    /// A message as sent, kept to sense: points on what's drawn on, a
    /// line neither invisible nor a flood, no more points than one holds.
    pub fn decode(bytes: &[u8]) -> Option<Self> {
        let mut ink: Self = serde_json::from_slice(bytes).ok()?;
        match &mut ink {
            Ink::Stroke { on, width, points, .. } => {
                if !surface_ok(on) || points.len() > MOST_POINTS {
                    return None;
                }
                *width = if width.is_finite() {
                    width.clamp(0.001, 0.05)
                } else {
                    0.004
                };
                for p in points.iter_mut() {
                    *p = [fraction(p[0]), fraction(p[1])];
                }
            }
            Ink::Pointer { on, at } => {
                if !surface_ok(on) {
                    return None;
                }
                if let Some(p) = at {
                    *p = [fraction(p[0]), fraction(p[1])];
                }
            }
            Ink::Clear { on } => {
                if !surface_ok(on) {
                    return None;
                }
            }
            Ink::Board { .. } => {}
        }
        Some(ink)
    }

    /// Whether it goes reliably: all but where someone points, which the
    /// next one replaces anyway.
    fn reliable(&self) -> bool {
        !matches!(self, Ink::Pointer { .. })
    }
}

fn surface_ok(on: &str) -> bool {
    on.len() <= 512 && (on.starts_with("screen:") || on.starts_with("board:"))
}

/// What's heard about drawing in the call.
#[derive(Debug, Clone, PartialEq)]
pub enum InkEvent {
    /// A message from participant `from`.
    Ink { from: String, ink: Ink },
    /// A board's picture, from its owner.
    Picture {
        from: String,
        id: String,
        bytes: Arc<Vec<u8>>,
    },
    /// Someone came into the call: a board's owner passes on what's on it.
    Joined { identity: String },
    /// Someone left: their pointer and board go.
    Left { identity: String },
}

impl Call {
    /// Sends `ink` to everyone in the call, or to participant `to` alone.
    pub async fn send_ink(&self, ink: &Ink, to: Option<&str>) -> Result<()> {
        self.livekit()
            .local_participant()
            .publish_data(DataPacket {
                payload: ink.encode(),
                topic: Some(TOPIC.to_owned()),
                reliable: ink.reliable(),
                destination_identities: to.map(|t| vec![ParticipantIdentity(t.to_owned())]).unwrap_or_default(),
            })
            .await
            .map_err(|e| Error::Media(format!("drawing: {e}")))
    }

    /// Sends our board's picture, named `id`, to everyone or to `to`.
    pub async fn send_ink_picture(&self, id: &str, bytes: &[u8], to: Option<&str>) -> Result<()> {
        if bytes.len() > MOST_PICTURE {
            return Err(Error::Invalid("That picture's too big for a board (8 MB at most).".into()));
        }
        let mut options = SendByteOptions::new_with_topic(PICTURE_TOPIC)
            .with_name(id)
            .with_compress(false);
        if let Some(to) = to {
            options = options.with_destination_identity(to.to_owned());
        }
        self.livekit()
            .local_participant()
            .send_bytes(bytes, options)
            .await
            .map(|_| ())
            .map_err(|e| Error::Media(format!("the board's picture: {e}")))
    }

    /// Our participant's identity in the call, as others' messages name us.
    pub fn own_identity(&self) -> String {
        self.livekit().local_participant().identity().0
    }

    /// What's heard about drawing, until the call's over.
    /// Called off the runtime, nothing's heard, rather than a panic.
    pub fn ink(&self) -> mpsc::UnboundedReceiver<InkEvent> {
        let (tx, rx) = mpsc::unbounded_channel();
        match tokio::runtime::Handle::try_current() {
            Ok(runtime) => drop(runtime.spawn(listen(self.events(), tx))),
            Err(_) => tracing::error!("drawing isn't heard: asked for off the runtime"),
        }
        rx
    }
}

async fn listen(mut events: broadcast::Receiver<RoomEvent>, tx: mpsc::UnboundedSender<InkEvent>) {
    loop {
        let event = match events.recv().await {
            Ok(event) => event,
            Err(broadcast::error::RecvError::Lagged(_)) => continue,
            Err(broadcast::error::RecvError::Closed) => return,
        };
        let heard = match event {
            RoomEvent::DataReceived {
                payload,
                topic: Some(topic),
                participant: Some(p),
                ..
            } if topic == TOPIC => Ink::decode(&payload).map(|ink| InkEvent::Ink {
                from: p.identity().0,
                ink,
            }),
            RoomEvent::ByteStreamOpened {
                reader,
                topic,
                participant_identity,
            } if topic == PICTURE_TOPIC => {
                let Some(reader) = reader.take() else { continue };
                let id = reader.info().name.clone();
                let tx = tx.clone();
                tokio::spawn(async move {
                    if reader.info().total_length.is_some_and(|n| n as usize > MOST_PICTURE) {
                        return;
                    }
                    if let Ok(bytes) = reader.read_all().await
                        && bytes.len() <= MOST_PICTURE
                    {
                        let _ = tx.send(InkEvent::Picture {
                            from: participant_identity.0,
                            id,
                            bytes: Arc::new(bytes.to_vec()),
                        });
                    }
                });
                None
            }
            RoomEvent::ParticipantConnected(p) => Some(InkEvent::Joined {
                identity: p.identity().0,
            }),
            RoomEvent::ParticipantDisconnected(p) => Some(InkEvent::Left {
                identity: p.identity().0,
            }),
            _ => None,
        };
        if let Some(heard) = heard
            && tx.send(heard).is_err()
        {
            return;
        }
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn strokes_go_compactly_and_come_back_kept_to_sense() {
        let ink = Ink::Stroke {
            on: "screen:@ann:example.org:DEV".into(),
            id: 3,
            color: 0xFFFF0000,
            width: 0.004,
            points: vec![[0.25, 0.5], [0.3, 0.55]],
            end: false,
            by: None,
        };
        let bytes = ink.encode();
        let json = String::from_utf8(bytes.clone()).unwrap();
        assert!(
            json.starts_with(r#"{"t":"stroke","on":"screen:@ann:example.org:DEV","id":3,"c":4294901760,"w":0.004"#),
            "{json}"
        );
        assert!(!json.contains("end") && !json.contains("by"), "{json}");
        assert_eq!(Ink::decode(&bytes), Some(ink));

        // Off the edge, a silly width, past what a number holds: kept to
        // what's drawn on.
        let wild = br#"{"t":"stroke","on":"board:@b:x:D","id":1,"c":0,"w":9,"p":[[-1,2],[0.5,1e40]],"end":true}"#;
        let Some(Ink::Stroke { width, points, end, .. }) = Ink::decode(wild) else {
            panic!()
        };
        assert_eq!(width, 0.05);
        assert_eq!(points, vec![[0.0, 1.0], [0.5, 0.0]]);
        assert!(end);
        let pointer = br#"{"t":"pointer","on":"screen:x","at":[0.5,0.5]}"#;
        assert!(Ink::decode(pointer).is_some());

        // Not on a screen or a board, too many points, or not ours at all.
        assert_eq!(Ink::decode(br#"{"t":"clear","on":"somewhere"}"#), None);
        let flood = Ink::Stroke {
            on: "board:x".into(),
            id: 1,
            color: 0,
            width: 0.004,
            points: vec![[0.1, 0.1]; MOST_POINTS + 1],
            end: false,
            by: None,
        };
        assert_eq!(Ink::decode(&flood.encode()), None);
        assert_eq!(Ink::decode(b"{\"t\":\"game\"}"), None);
        assert_eq!(Ink::decode(b"not json"), None);
    }

    #[test]
    fn a_board_says_what_it_is_drawn_on() {
        let open = Ink::Board {
            open: true,
            background: Some(Background::Picture("p1".into())),
        };
        assert_eq!(
            String::from_utf8(open.encode()).unwrap(),
            r#"{"t":"board","open":true,"background":{"picture":"p1"}}"#
        );
        assert_eq!(Ink::decode(&open.encode()), Some(open));
        let closed = Ink::Board {
            open: false,
            background: None,
        };
        assert_eq!(
            String::from_utf8(closed.encode()).unwrap(),
            r#"{"t":"board","open":false}"#
        );
        assert!(
            !Ink::Pointer {
                on: "board:x".into(),
                at: None
            }
            .reliable()
        );
        assert!(closed.reliable());
    }
}
