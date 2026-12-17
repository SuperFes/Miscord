//! How good a voice channel's call sounds and looks, as Discord's bitrate:
//! set in the channel's settings (`com.miscord.channel`'s `voice_kbps`,
//! what every Miscord in the call sends its voice at, and `stream_kbps`,
//! the most a shared screen is sent at, whatever its sharer picks), under a
//! ceiling the server's admins set (`com.miscord.server`'s
//! `max_voice_kbps` and `max_stream_kbps`), as it's their bandwidth.
//! Element still joins, sending at its own quality. All whole numbers, as
//! room events can't hold fractions; 0, or nothing, for the default.

use matrix_sdk::Room;
use serde_json::Value;

use crate::servers::{CHANNEL_EVENT, Content, LOOK_EVENT, fetched_content, stored_content};
use crate::session::{Error, Result};

/// The microphone's quality to pick from, in kbps; 0 leaves it to WebRTC
/// (about 32, for speech).
pub const VOICE_KBPS: [u32; 4] = [0, 64, 96, 128];
/// The most a shared screen's sent at, in kbps; 0 for what its sharer
/// picks ([`crate::screen::GoLive`]).
pub const STREAM_KBPS: [u32; 5] = [0, 3_000, 6_000, 10_000, 15_000];

/// Music mode's voice at least, in kbps: an instrument or a game's sound
/// needs more than speech.
pub const MUSIC_KBPS: u32 = 128;

/// The highest either may be set to.
const VOICE_MAX: u32 = 510;
const STREAM_MAX: u32 = 50_000;

/// A quality, or a ceiling on one; 0 for the default, or no ceiling.
#[derive(Debug, Clone, Copy, Default, PartialEq, Eq, serde::Serialize)]
pub struct Quality {
    pub voice_kbps: u32,
    pub stream_kbps: u32,
}

impl Quality {
    /// What a call in a channel set to `self` sends at, under `ceiling`.
    pub fn under(self, ceiling: Quality) -> Quality {
        fn capped(wanted: u32, most: u32) -> u32 {
            match (wanted, most) {
                (0, _) | (_, 0) => wanted,
                (w, m) => w.min(m),
            }
        }
        Quality {
            voice_kbps: capped(self.voice_kbps, ceiling.voice_kbps),
            // Both are ceilings on what the sharer picks.
            stream_kbps: match (self.stream_kbps, ceiling.stream_kbps) {
                (0, most) => most,
                (s, most) => capped(s, most),
            },
        }
    }

    /// For music mode: voice at least [`MUSIC_KBPS`].
    pub fn for_music(self) -> Quality {
        Quality {
            voice_kbps: self.voice_kbps.max(MUSIC_KBPS),
            ..self
        }
    }

    /// The microphone's bitrate, in bits a second, when set.
    pub fn voice_bps(self) -> Option<u64> {
        (self.voice_kbps > 0).then(|| u64::from(self.voice_kbps) * 1000)
    }

    /// A screen shared at `wanted` kbps, in bits a second: no more than
    /// this, when it's set.
    pub fn stream_bps(self, wanted: u32) -> u64 {
        let kbps = match self.stream_kbps {
            0 => wanted,
            most => wanted.min(most),
        };
        u64::from(kbps) * 1000
    }

    fn check(self) -> Result<Self> {
        if self.voice_kbps > VOICE_MAX || self.stream_kbps > STREAM_MAX {
            return Err(Error::Invalid(format!(
                "voice is at most {VOICE_MAX} kbps and a stream {STREAM_MAX} kbps"
            )));
        }
        Ok(self)
    }
}

fn read(content: &Content, voice: &str, stream: &str) -> Quality {
    let kbps = |key: &str, most: u32| {
        content
            .get(key)
            .and_then(Value::as_u64)
            .map_or(0, |k| k.min(u64::from(most)) as u32)
    };
    Quality {
        voice_kbps: kbps(voice, VOICE_MAX),
        stream_kbps: kbps(stream, STREAM_MAX),
    }
}

fn write(content: &mut Content, voice: &str, stream: &str, quality: Quality) {
    for (key, kbps) in [(voice, quality.voice_kbps), (stream, quality.stream_kbps)] {
        match kbps {
            0 => content.remove(key),
            k => content.insert(key.into(), k.into()),
        };
    }
}

async fn content(room: &Room, event_type: &str) -> Content {
    match stored_content(room, event_type).await {
        Some(c) => c,
        None => fetched_content(&room.client(), room.room_id(), event_type)
            .await
            .unwrap_or_default(),
    }
}

/// A channel's quality, as set in its settings.
pub async fn channel(room: &Room) -> Quality {
    read(&content(room, CHANNEL_EVENT).await, "voice_kbps", "stream_kbps")
}

/// Sets a channel's quality, keeping the rest of its settings.
pub async fn set_channel(room: &Room, quality: Quality) -> Result<()> {
    let quality = quality.check()?;
    let mut content = fetched_content(&room.client(), room.room_id(), CHANNEL_EVENT).await?;
    write(&mut content, "voice_kbps", "stream_kbps", quality);
    room.send_state_event_raw(CHANNEL_EVENT, "", Value::Object(content))
        .await?;
    Ok(())
}

/// The most a server's voice channels may be set to.
pub async fn ceiling(server: &Room) -> Quality {
    read(&content(server, LOOK_EVENT).await, "max_voice_kbps", "max_stream_kbps")
}

/// Sets the most a server's voice channels may be set to, keeping the rest
/// of its look.
pub async fn set_ceiling(server: &Room, quality: Quality) -> Result<()> {
    let quality = quality.check()?;
    let mut content = fetched_content(&server.client(), server.room_id(), LOOK_EVENT).await?;
    write(&mut content, "max_voice_kbps", "max_stream_kbps", quality);
    server
        .send_state_event_raw(LOOK_EVENT, "", Value::Object(content))
        .await?;
    Ok(())
}

/// What a call in `room` sends at: the channel's quality under its
/// server's ceiling.
pub async fn for_call(room: &Room) -> Quality {
    channel(room).await.under(server_ceiling(room).await)
}

/// What music mode sends at: the channel's quality, but voice at least
/// [`MUSIC_KBPS`], still under its server's ceiling.
pub async fn for_music(room: &Room) -> Quality {
    channel(room).await.for_music().under(server_ceiling(room).await)
}

/// The ceiling of the server `room` is in; none outside one.
async fn server_ceiling(room: &Room) -> Quality {
    let server = match crate::notifications::server_of(room).await {
        Some((id, _, _)) => {
            let id = matrix_sdk::ruma::RoomId::parse(&id).ok();
            id.and_then(|id| room.client().get_room(&id))
        }
        None => None,
    };
    match server {
        Some(server) => ceiling(&server).await,
        None => Quality::default(),
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn a_channel_sends_under_its_servers_ceiling() {
        let q = |voice_kbps, stream_kbps| Quality {
            voice_kbps,
            stream_kbps,
        };
        assert_eq!(q(128, 15_000).under(q(0, 0)), q(128, 15_000), "no ceiling");
        assert_eq!(q(128, 15_000).under(q(96, 6_000)), q(96, 6_000));
        assert_eq!(
            q(64, 0).under(q(96, 10_000)),
            q(64, 10_000),
            "under it already, and the server's for a stream the channel leaves"
        );
        assert_eq!(
            q(0, 0).under(q(64, 1_500)),
            q(0, 1_500),
            "the server's says for an unset channel"
        );
        assert_eq!(q(0, 0).stream_bps(6_000), 6_000_000, "as the sharer picks");
        assert_eq!(q(0, 3_000).stream_bps(6_000), 3_000_000);
        assert_eq!(q(0, 10_000).stream_bps(6_000), 6_000_000);
        assert_eq!(q(0, 0).voice_bps(), None);
        assert_eq!(q(96, 0).voice_bps(), Some(96_000));
    }

    #[test]
    fn music_is_sent_at_128_kbps_or_better_under_the_ceiling() {
        let q = |voice_kbps, stream_kbps| Quality {
            voice_kbps,
            stream_kbps,
        };
        assert_eq!(q(0, 0).for_music(), q(128, 0));
        assert_eq!(q(256, 6_000).for_music(), q(256, 6_000), "a better channel stays");
        assert_eq!(
            q(0, 0).for_music().under(q(96, 0)),
            q(96, 0),
            "the server's ceiling holds"
        );
    }

    #[test]
    fn whole_numbers_in_and_out() {
        let mut content = Content::new();
        content.insert("slow_mode".into(), 30.into());
        write(
            &mut content,
            "voice_kbps",
            "stream_kbps",
            Quality {
                voice_kbps: 96,
                stream_kbps: 0,
            },
        );
        assert_eq!(
            Value::Object(content.clone()),
            serde_json::json!({ "slow_mode": 30, "voice_kbps": 96 })
        );
        assert_eq!(
            read(&content, "voice_kbps", "stream_kbps"),
            Quality {
                voice_kbps: 96,
                stream_kbps: 0
            }
        );
        write(&mut content, "voice_kbps", "stream_kbps", Quality::default());
        assert_eq!(Value::Object(content.clone()), serde_json::json!({ "slow_mode": 30 }));
        content.insert("voice_kbps".into(), 9_000.into());
        assert_eq!(
            read(&content, "voice_kbps", "stream_kbps").voice_kbps,
            VOICE_MAX,
            "kept to what's sane"
        );
        assert!(
            Quality {
                voice_kbps: 600,
                stream_kbps: 0
            }
            .check()
            .is_err()
        );
    }
}
