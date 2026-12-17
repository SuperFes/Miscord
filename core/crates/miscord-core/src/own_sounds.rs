//! Sounds of our own for the soundboard, as Discord's: clips made from a
//! sound file (MP3, Ogg Vorbis, FLAC, WAV or M4A), cut to five seconds,
//! and the entrance sound everyone hears as we join a call (one of ours or
//! one of Miscord's). Kept in account data, `com.miscord.soundboard`, so
//! every device of ours has them:
//!
//! ```json
//! {"clips": [{"id": "k3v9", "name": "Bonk", "emoji": "🔨", "url": "mxc://…", "duration_ms": 1200}],
//!  "entrance": "k3v9"}
//! ```
//!
//! Each clip is uploaded as a mono 16-bit WAV at the call's rate, so
//! playing it needs no decoding; `entrance` is a clip's `id`, or the name
//! of one of Miscord's (`air-horn`).

use std::io::Cursor;

use matrix_sdk::Client;
use matrix_sdk::ruma::events::GlobalAccountDataEventType;
use serde::{Deserialize, Serialize};
use tokio::sync::watch;

use crate::audio::RATE;
use crate::session::{Error, Result};

pub const EVENT: &str = "com.miscord.soundboard";

/// The longest a clip plays, as Discord's (5.2 s); longer sounds are cut.
pub const MAX_MS: u64 = 5200;

/// How many clips of our own there may be.
pub const MAX_CLIPS: usize = 30;

/// The longest a clip's name is.
pub const MAX_NAME: usize = 32;

/// The biggest file taken in: a few minutes of MP3, more than a clip needs.
pub const MAX_FILE: usize = 20 * 1024 * 1024;

#[derive(Debug, Clone, PartialEq, Eq, Default, Serialize, Deserialize)]
pub struct OwnSounds {
    #[serde(default)]
    pub clips: Vec<OwnClip>,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub entrance: Option<String>,
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct OwnClip {
    pub id: String,
    pub name: String,
    #[serde(default)]
    pub emoji: String,
    pub url: String,
    #[serde(default)]
    pub duration_ms: u64,
}

/// `data`, a sound file, as mono samples at the call's rate, cut to
/// [`MAX_MS`]. `extension` helps tell what it is.
pub fn decode(data: Vec<u8>, extension: Option<&str>) -> Result<Vec<i16>> {
    use symphonia::core::audio::SampleBuffer;
    use symphonia::core::codecs::{CODEC_TYPE_NULL, DecoderOptions};
    use symphonia::core::formats::FormatOptions;
    use symphonia::core::io::MediaSourceStream;
    use symphonia::core::meta::MetadataOptions;
    use symphonia::core::probe::Hint;

    let unreadable = || Error::Invalid("That isn't a sound Miscord can read.".to_owned());
    if data.len() > MAX_FILE {
        return Err(Error::Invalid("That sound file is too big (20 MB at most).".to_owned()));
    }
    let mut hint = Hint::new();
    if let Some(extension) = extension {
        hint.with_extension(extension);
    }
    let stream = MediaSourceStream::new(Box::new(Cursor::new(data)), Default::default());
    let probed = symphonia::default::get_probe()
        .format(&hint, stream, &FormatOptions::default(), &MetadataOptions::default())
        .map_err(|_| unreadable())?;
    let mut format = probed.format;
    let track = format
        .tracks()
        .iter()
        .find(|t| t.codec_params.codec != CODEC_TYPE_NULL)
        .ok_or_else(unreadable)?;
    let track_id = track.id;
    let rate = track.codec_params.sample_rate.ok_or_else(unreadable)?;
    let mut decoder = symphonia::default::get_codecs()
        .make(&track.codec_params, &DecoderOptions::default())
        .map_err(|_| unreadable())?;
    let most = (u64::from(rate) * MAX_MS / 1000) as usize;
    let mut mono: Vec<i16> = Vec::new();
    while mono.len() < most {
        let packet = match format.next_packet() {
            Ok(p) => p,
            Err(_) => break,
        };
        if packet.track_id() != track_id {
            continue;
        }
        let decoded = match decoder.decode(&packet) {
            Ok(d) => d,
            // A damaged packet: skip it, as players do.
            Err(symphonia::core::errors::Error::DecodeError(_)) => continue,
            Err(_) => break,
        };
        let channels = decoded.spec().channels.count().max(1);
        let mut buffer = SampleBuffer::<f32>::new(decoded.capacity() as u64, *decoded.spec());
        buffer.copy_interleaved_ref(decoded);
        for frame in buffer.samples().chunks(channels) {
            let sum: f32 = frame.iter().sum();
            mono.push((sum / channels as f32 * 32768.0).round().clamp(-32768.0, 32767.0) as i16);
        }
    }
    mono.truncate(most);
    if mono.is_empty() {
        return Err(unreadable());
    }
    Ok(crate::audio::resample(&mono, rate))
}

/// `samples` at the call's rate as a mono 16-bit WAV file.
pub fn wav(samples: &[i16]) -> Vec<u8> {
    let data = (samples.len() * 2) as u32;
    let mut out = Vec::with_capacity(44 + data as usize);
    out.extend_from_slice(b"RIFF");
    out.extend_from_slice(&(36 + data).to_le_bytes());
    out.extend_from_slice(b"WAVEfmt ");
    out.extend_from_slice(&16u32.to_le_bytes());
    out.extend_from_slice(&1u16.to_le_bytes());
    out.extend_from_slice(&1u16.to_le_bytes());
    out.extend_from_slice(&RATE.to_le_bytes());
    out.extend_from_slice(&(RATE * 2).to_le_bytes());
    out.extend_from_slice(&2u16.to_le_bytes());
    out.extend_from_slice(&16u16.to_le_bytes());
    out.extend_from_slice(b"data");
    out.extend_from_slice(&data.to_le_bytes());
    for s in samples {
        out.extend_from_slice(&s.to_le_bytes());
    }
    out
}

/// Ours, as sync last brought them.
pub async fn sounds(client: &Client) -> OwnSounds {
    match client
        .account()
        .account_data_raw(GlobalAccountDataEventType::from(EVENT))
        .await
    {
        Ok(Some(raw)) => serde_json::from_str(raw.json().get()).unwrap_or_default(),
        _ => OwnSounds::default(),
    }
}

async fn save(client: &Client, sounds: &OwnSounds) -> Result<()> {
    let raw = matrix_sdk::ruma::serde::Raw::new(sounds)?.cast_unchecked();
    client
        .account()
        .set_account_data_raw(GlobalAccountDataEventType::from(EVENT), raw)
        .await?;
    Ok(())
}

/// Adds a clip made from `data`, a sound file called `filename`, named
/// `name` with `emoji`. Returns ours as they are now.
pub async fn add(client: &Client, name: &str, emoji: &str, data: Vec<u8>, filename: &str) -> Result<OwnSounds> {
    let name: String = name.split_whitespace().collect::<Vec<_>>().join(" ");
    if name.is_empty() {
        return Err(Error::Invalid("Give the sound a name.".to_owned()));
    }
    let mut sounds = sounds(client).await;
    if sounds.clips.len() >= MAX_CLIPS {
        return Err(Error::Invalid("You can have 30 sounds of your own at most.".to_owned()));
    }
    let extension = std::path::Path::new(filename)
        .extension()
        .and_then(|e| e.to_str())
        .map(str::to_owned);
    let samples = tokio::task::spawn_blocking(move || decode(data, extension.as_deref()))
        .await
        .map_err(|e| Error::Media(e.to_string()))??;
    let url = client
        .media()
        .upload(&"audio/wav".parse().expect("a MIME type"), wav(&samples), None)
        .await?
        .content_uri;
    let mut id = [0u8; 6];
    getrandom::fill(&mut id).map_err(|e| Error::Media(e.to_string()))?;
    sounds.clips.push(OwnClip {
        id: id.iter().map(|b| format!("{b:02x}")).collect(),
        name: name.chars().take(MAX_NAME).collect(),
        emoji: emoji.trim().chars().take(8).collect(),
        url: url.to_string(),
        duration_ms: samples.len() as u64 * 1000 / u64::from(RATE),
    });
    save(client, &sounds).await?;
    Ok(sounds)
}

/// Takes clip `id` away, and as the entrance sound if it was.
pub async fn remove(client: &Client, id: &str) -> Result<OwnSounds> {
    let mut sounds = sounds(client).await;
    sounds.clips.retain(|c| c.id != id);
    if sounds.entrance.as_deref() == Some(id) {
        sounds.entrance = None;
    }
    save(client, &sounds).await?;
    Ok(sounds)
}

/// Sets the entrance sound: one of our clips' `id`s, the name of one of
/// Miscord's, or none.
pub async fn set_entrance(client: &Client, entrance: Option<&str>) -> Result<OwnSounds> {
    let mut sounds = sounds(client).await;
    sounds.entrance = entrance.map(str::to_owned).filter(|e| !e.is_empty());
    save(client, &sounds).await?;
    Ok(sounds)
}

/// A clip's sound, the WAV file it was uploaded as, from the media cache
/// once fetched.
pub async fn clip_wav(client: &Client, url: &str) -> Result<Vec<u8>> {
    use matrix_sdk::media::{MediaFormat, MediaRequestParameters};
    use matrix_sdk::ruma::events::room::MediaSource;
    let uri = matrix_sdk::ruma::OwnedMxcUri::from(url);
    uri.validate().map_err(|e| Error::Media(e.to_string()))?;
    let request = MediaRequestParameters {
        source: MediaSource::Plain(uri),
        format: MediaFormat::File,
    };
    Ok(client.media().get_media_content(&request, true).await?)
}

/// Keeps `sounds` current: ours now, then as sync brings changes from our
/// other devices.
pub async fn follow(client: Client, sounds_tx: watch::Sender<OwnSounds>) {
    let handler = {
        let sounds_tx = sounds_tx.clone();
        client.add_event_handler(
            move |event: matrix_sdk::ruma::serde::Raw<matrix_sdk::ruma::events::AnyGlobalAccountDataEvent>| {
                let sounds_tx = sounds_tx.clone();
                async move {
                    if event.get_field::<String>("type").ok().flatten().as_deref() == Some(EVENT)
                        && let Ok(Some(content)) = event.get_field::<OwnSounds>("content")
                    {
                        sounds_tx.send_if_modified(|now| {
                            let changed = *now != content;
                            *now = content;
                            changed
                        });
                    }
                }
            },
        )
    };
    struct Remove(Client, Option<matrix_sdk::event_handler::EventHandlerHandle>);
    impl Drop for Remove {
        fn drop(&mut self) {
            if let Some(handle) = self.1.take() {
                self.0.remove_event_handler(handle);
            }
        }
    }
    let _remove = Remove(client.clone(), Some(handler));
    let now = sounds(&client).await;
    sounds_tx.send_if_modified(|was| {
        let changed = *was != now;
        *was = now;
        changed
    });
    std::future::pending::<()>().await;
}

#[cfg(test)]
mod tests {
    use super::*;

    fn tone(rate: u32, seconds: f32, channels: usize) -> Vec<u8> {
        let frames = (rate as f32 * seconds) as usize;
        let mut out = Vec::new();
        let data = (frames * channels * 2) as u32;
        out.extend_from_slice(b"RIFF");
        out.extend_from_slice(&(36 + data).to_le_bytes());
        out.extend_from_slice(b"WAVEfmt ");
        out.extend_from_slice(&16u32.to_le_bytes());
        out.extend_from_slice(&1u16.to_le_bytes());
        out.extend_from_slice(&(channels as u16).to_le_bytes());
        out.extend_from_slice(&rate.to_le_bytes());
        out.extend_from_slice(&(rate * 2 * channels as u32).to_le_bytes());
        out.extend_from_slice(&((2 * channels) as u16).to_le_bytes());
        out.extend_from_slice(&16u16.to_le_bytes());
        out.extend_from_slice(b"data");
        out.extend_from_slice(&data.to_le_bytes());
        for i in 0..frames {
            let s = ((i as f32 * 440.0 * std::f32::consts::TAU / rate as f32).sin() * 8000.0) as i16;
            for c in 0..channels {
                // The left alone, so a mix to mono halves it.
                let s = if c == 0 { s } else { 0 };
                out.extend_from_slice(&s.to_le_bytes());
            }
        }
        out
    }

    #[test]
    fn a_sound_file_becomes_mono_at_the_calls_rate_cut_to_five_seconds() {
        let short = decode(tone(44_100, 1.0, 2), Some("wav")).unwrap();
        assert!((short.len() as i64 - RATE as i64).abs() < 100, "{}", short.len());
        let peak = short.iter().map(|s| s.unsigned_abs()).max().unwrap();
        assert!((3500..=4100).contains(&peak), "the two sides mixed: {peak}");

        let long = decode(tone(48_000, 9.0, 1), Some("wav")).unwrap();
        assert_eq!(long.len() as u64, u64::from(RATE) * MAX_MS / 1000);

        assert!(decode(b"not a sound at all".to_vec(), None).is_err());
    }

    #[test]
    fn a_clip_is_kept_as_a_wav_miscord_reads_back() {
        let samples: Vec<i16> = (0..480).map(|i| (i * 10) as i16).collect();
        let file = wav(&samples);
        assert_eq!(&file[..4], b"RIFF");
        assert_eq!(decode(file, Some("wav")).unwrap(), samples);
    }

    #[test]
    fn what_is_kept_reads_back_and_bits_of_it_can_be_missing() {
        let sounds: OwnSounds = serde_json::from_str(
            r#"{"clips": [{"id": "a", "name": "Bonk", "url": "mxc://x/y"}], "entrance": "air-horn"}"#,
        )
        .unwrap();
        assert_eq!(sounds.clips[0].emoji, "");
        assert_eq!(sounds.entrance.as_deref(), Some("air-horn"));
        assert_eq!(serde_json::from_str::<OwnSounds>("{}").unwrap(), OwnSounds::default());
    }
}
