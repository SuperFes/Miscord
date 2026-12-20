//! Watching together in a call: a video played in step for everyone in it,
//! as Discord's Watch Together. Each of us streams it ourselves, never
//! re-encoded nor sent through someone's upload; what's shared is only
//! what's playing, whether it's playing, and where it's got to.
//!
//! That goes as LiveKit data messages on [`TOPIC`], encrypted with the
//! call's keys when the call is, and only to those in the call. Each
//! change carries a number one past the highest seen, so the latest wins
//! whoever made it, ties going to the higher identity; whoever made it
//! says where it's got to every few seconds while it plays, the same
//! number again, so those who fell behind catch up. Someone coming in asks
//! and is told.
//!
//! What's watched is a link (a video file, or a PeerTube video's, found
//! by [`resolve`]), a video in the room, by its source as the room's
//! message has it, which each of us fetches (and decrypts) as we'd play
//! it there, or something on a Jellyfin server, which each of us streams
//! with our own sign-in.

use std::time::Duration;

use livekit::DataPacket;
use livekit::prelude::{ParticipantIdentity, RoomEvent};
use matrix_sdk::reqwest::Url;
use serde::{Deserialize, Serialize};
use tokio::sync::{broadcast, mpsc};

use crate::calls::Call;
use crate::session::{Error, Result};

/// The data messages' topic.
pub const TOPIC: &str = "com.miscord.watch";

/// The longest link, title or room source taken.
const MOST_TEXT: usize = 16 * 1024;

/// What's watched.
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize)]
#[serde(tag = "kind", rename_all = "snake_case")]
pub enum Source {
    /// Played straight from `url`, an http(s) link to the video itself.
    Link { url: String },
    /// A video in the room, by its message's source (`mxc://`, and its
    /// keys when it's encrypted), and its file's name.
    Room { source: String, filename: String },
    /// Something on a Jellyfin server, by the server's id and the item's;
    /// each of us streams it with our own sign-in ([`crate::jellyfin`]).
    /// `url` is where whoever put it on reaches the server, to offer
    /// signing in there to those who haven't.
    Jellyfin { server_id: String, url: String, item: String },
}

/// One message about watching together.
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize)]
#[serde(tag = "t", rename_all = "snake_case")]
pub enum Watch {
    /// What's watched and where it's got to, as of change `seq`; `None`
    /// for nothing, as it stopped.
    State {
        seq: u64,
        #[serde(default, skip_serializing_if = "Option::is_none")]
        watching: Option<Watching>,
    },
    /// Someone's come, or opened it: whoever has it says.
    Ask,
}

/// What's watched, and where.
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize)]
pub struct Watching {
    pub source: Source,
    pub title: String,
    pub playing: bool,
    /// Where it had got to as this was sent, in milliseconds.
    pub position_ms: u64,
}

impl Watch {
    pub fn encode(&self) -> Vec<u8> {
        serde_json::to_vec(self).unwrap_or_default()
    }

    /// A message as sent, kept to sense: a link to a website, nothing
    /// longer than it should be.
    pub fn decode(bytes: &[u8]) -> Option<Self> {
        if bytes.len() > MOST_TEXT * 3 {
            return None;
        }
        let watch: Self = serde_json::from_slice(bytes).ok()?;
        if let Watch::State { watching: Some(w), .. } = &watch {
            let fits = |s: &str| s.len() <= MOST_TEXT;
            let ok = fits(&w.title)
                && match &w.source {
                    Source::Link { url } => fits(url) && web_link(url),
                    Source::Room { source, filename } => fits(source) && fits(filename),
                    Source::Jellyfin { server_id, url, item } => {
                        fits(url)
                            && web_link(url)
                            && crate::jellyfin::check_id(server_id).is_ok()
                            && crate::jellyfin::check_id(item).is_ok()
                    }
                };
            if !ok {
                return None;
            }
        }
        Some(watch)
    }
}

/// Only http(s), so nothing's opened from someone's disk or a stranger
/// protocol mpv knows.
fn web_link(url: &str) -> bool {
    matches!(Url::parse(url), Ok(u) if u.scheme() == "https" || u.scheme() == "http")
}

/// What's heard about watching together.
#[derive(Debug, Clone, PartialEq)]
pub enum WatchEvent {
    /// A message from participant `from`.
    Watch { from: String, watch: Watch },
    /// Someone came into the call: whoever has something on tells them.
    Joined { identity: String },
}

impl Call {
    /// Sends `watch` to everyone in the call, or to participant `to` alone.
    pub async fn send_watch(&self, watch: &Watch, to: Option<&str>) -> Result<()> {
        self.livekit()
            .local_participant()
            .publish_data(DataPacket {
                payload: watch.encode(),
                topic: Some(TOPIC.to_owned()),
                reliable: true,
                destination_identities: to.map(|t| vec![ParticipantIdentity(t.to_owned())]).unwrap_or_default(),
            })
            .await
            .map_err(|e| Error::Media(format!("watching together: {e}")))
    }

    /// What's heard about watching together, until the call's over.
    /// Called off the runtime, nothing's heard, rather than a panic.
    pub fn watch_together(&self) -> mpsc::UnboundedReceiver<WatchEvent> {
        let (tx, rx) = mpsc::unbounded_channel();
        match tokio::runtime::Handle::try_current() {
            Ok(runtime) => drop(runtime.spawn(listen(self.events(), tx))),
            Err(_) => tracing::error!("watching together isn't heard: asked for off the runtime"),
        }
        rx
    }
}

async fn listen(mut events: broadcast::Receiver<RoomEvent>, tx: mpsc::UnboundedSender<WatchEvent>) {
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
            } if topic == TOPIC => Watch::decode(&payload).map(|watch| WatchEvent::Watch {
                from: p.identity().0,
                watch,
            }),
            RoomEvent::ParticipantConnected(p) => Some(WatchEvent::Joined {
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

/// A link to watch, as what's played and its title: a PeerTube video's
/// page gives its file (the best up to 1080p, or its HLS playlist), with
/// the video's name; anything else is played as it is, named after its
/// file.
pub async fn resolve(link: &str) -> Result<(String, String)> {
    let url = Url::parse(link.trim()).map_err(|_| Error::Invalid("That isn't a link.".into()))?;
    if !web_link(url.as_str()) {
        return Err(Error::Invalid("Only http and https links can be watched.".into()));
    }
    if let Some(id) = peertube_id(&url) {
        let api = url
            .join(&format!("/api/v1/videos/{id}"))
            .map_err(|_| Error::Invalid("That isn't a link.".into()))?;
        let failed =
            |e: matrix_sdk::reqwest::Error| Error::Invalid(format!("Couldn't ask PeerTube about that video: {e}"));
        let body = crate::net::http()
            .get(api)
            .timeout(Duration::from_secs(20))
            .send()
            .await
            .and_then(|r| r.error_for_status())
            .map_err(failed)?
            .bytes()
            .await
            .map_err(failed)?;
        let video: serde_json::Value = serde_json::from_slice(&body)
            .map_err(|_| Error::Invalid("That PeerTube server's answer wasn't a video.".into()))?;
        if let Some(file) = peertube_file(&video) {
            let title = video["name"].as_str().unwrap_or("PeerTube").to_owned();
            return Ok((file, title));
        }
        return Err(Error::Invalid("That PeerTube video has no file to play.".into()));
    }
    let title = url
        .path_segments()
        .and_then(|mut s| s.next_back())
        .filter(|s| !s.is_empty())
        .map(percent_decode)
        .unwrap_or_else(|| url.host_str().unwrap_or("Video").to_owned());
    Ok((url.to_string(), title))
}

/// `%20` and the like, as the characters they stand for.
fn percent_decode(s: &str) -> String {
    let bytes = s.as_bytes();
    let mut out = Vec::with_capacity(bytes.len());
    let mut i = 0;
    while i < bytes.len() {
        let hex = |b: u8| (b as char).to_digit(16);
        if bytes[i] == b'%'
            && let (Some(&a), Some(&b)) = (bytes.get(i + 1), bytes.get(i + 2))
            && let (Some(a), Some(b)) = (hex(a), hex(b))
        {
            out.push((a * 16 + b) as u8);
            i += 3;
        } else {
            out.push(bytes[i]);
            i += 1;
        }
    }
    String::from_utf8_lossy(&out).into_owned()
}

/// A PeerTube watch page's video id: `/w/<id>` or `/videos/watch/<id>`.
fn peertube_id(url: &Url) -> Option<String> {
    let segments: Vec<&str> = url.path_segments()?.filter(|s| !s.is_empty()).collect();
    let id = match segments.as_slice() {
        ["w", id] => *id,
        ["videos", "watch", id] => *id,
        _ => return None,
    };
    // A playlist's page (`/w/p/...`) isn't one video.
    (id.len() >= 8 && id.chars().all(|c| c.is_ascii_alphanumeric() || c == '-')).then(|| id.to_owned())
}

/// The file a PeerTube video's API answer offers: its web videos' best up
/// to 1080p (or the smallest when all are bigger), else the HLS playlist.
fn peertube_file(video: &serde_json::Value) -> Option<String> {
    let files = video["files"].as_array().cloned().unwrap_or_default();
    let height = |f: &serde_json::Value| f["resolution"]["id"].as_u64().unwrap_or(0);
    let link = |f: &serde_json::Value| f["fileUrl"].as_str().filter(|u| web_link(u)).map(str::to_owned);
    let playable: Vec<_> = files.iter().filter(|f| height(f) > 0 && link(f).is_some()).collect();
    let best = playable
        .iter()
        .filter(|f| height(f) <= 1080)
        .max_by_key(|f| height(f))
        .or_else(|| playable.iter().min_by_key(|f| height(f)));
    if let Some(file) = best {
        return link(file);
    }
    video["streamingPlaylists"]
        .as_array()?
        .iter()
        .filter_map(|p| p["playlistUrl"].as_str())
        .find(|u| web_link(u))
        .map(str::to_owned)
}

#[cfg(test)]
mod tests {
    use super::*;
    use serde_json::json;

    #[test]
    fn a_state_goes_and_comes_back_the_same() {
        let watch = Watch::State {
            seq: 3,
            watching: Some(Watching {
                source: Source::Link {
                    url: "https://example.org/a.mp4".into(),
                },
                title: "a.mp4".into(),
                playing: true,
                position_ms: 61_000,
            }),
        };
        assert_eq!(Watch::decode(&watch.encode()), Some(watch));
        assert_eq!(
            Watch::decode(br#"{"t":"state","seq":4}"#),
            Some(Watch::State { seq: 4, watching: None })
        );
        assert_eq!(Watch::decode(br#"{"t":"ask"}"#), Some(Watch::Ask));
    }

    #[test]
    fn only_web_links_are_taken() {
        let state = |url: &str| {
            Watch::State {
                seq: 1,
                watching: Some(Watching {
                    source: Source::Link { url: url.into() },
                    title: "x".into(),
                    playing: false,
                    position_ms: 0,
                }),
            }
            .encode()
        };
        assert!(Watch::decode(&state("https://example.org/a.webm")).is_some());
        assert!(Watch::decode(&state("file:///etc/passwd")).is_none());
        assert!(Watch::decode(&state("ytdl://something")).is_none());
        assert!(Watch::decode(&state(&format!("https://x.org/{}", "a".repeat(MOST_TEXT)))).is_none());
    }

    #[test]
    fn peertube_pages_are_told_apart() {
        let id = |s: &str| peertube_id(&Url::parse(s).unwrap());
        assert_eq!(
            id("https://tube.example/w/9c9de5e8-0a1e-484a-b099-e80766180a6d").as_deref(),
            Some("9c9de5e8-0a1e-484a-b099-e80766180a6d")
        );
        assert_eq!(
            id("https://tube.example/videos/watch/kkGMgK9ZtnKfYAgnEtQxbv").as_deref(),
            Some("kkGMgK9ZtnKfYAgnEtQxbv")
        );
        assert_eq!(id("https://tube.example/w/p/kkGMgK9ZtnKfYAgnEtQxbv"), None);
        assert_eq!(id("https://example.org/movie.mp4"), None);
    }

    #[test]
    fn a_peertube_video_plays_its_best_file_up_to_1080p() {
        let video = json!({
            "files": [
                {"resolution": {"id": 480}, "fileUrl": "https://t.example/480.mp4"},
                {"resolution": {"id": 2160}, "fileUrl": "https://t.example/2160.mp4"},
                {"resolution": {"id": 1080}, "fileUrl": "https://t.example/1080.mp4"},
                {"resolution": {"id": 0}, "fileUrl": "https://t.example/audio.mp4"},
            ],
        });
        assert_eq!(peertube_file(&video).as_deref(), Some("https://t.example/1080.mp4"));
        let only_4k = json!({"files": [{"resolution": {"id": 2160}, "fileUrl": "https://t.example/2160.mp4"}]});
        assert_eq!(peertube_file(&only_4k).as_deref(), Some("https://t.example/2160.mp4"));
        let hls = json!({"files": [], "streamingPlaylists": [{"playlistUrl": "https://t.example/master.m3u8"}]});
        assert_eq!(peertube_file(&hls).as_deref(), Some("https://t.example/master.m3u8"));
        assert_eq!(peertube_file(&json!({})), None);
    }

    #[tokio::test]
    async fn a_plain_link_is_played_as_it_is_named_after_its_file() {
        let (url, title) = resolve(" https://example.org/films/My%20Film.webm ").await.unwrap();
        assert_eq!(url, "https://example.org/films/My%20Film.webm");
        assert_eq!(title, "My Film.webm");
        assert!(resolve("file:///home/me/film.mp4").await.is_err());
        assert!(resolve("not a link").await.is_err());
    }
}
