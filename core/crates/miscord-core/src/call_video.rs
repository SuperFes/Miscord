//! Video in calls: cameras and screens others share, as RGBA frames for the
//! platform's texture to draw. A video is only sent to us while something
//! watches it, as Discord only streams what's on screen.

use std::collections::HashMap;
use std::sync::atomic::{AtomicU64, Ordering};
use std::sync::{Arc, Mutex};

use futures_util::StreamExt;
use livekit::prelude::{RemoteTrack, RemoteTrackPublication, RemoteVideoTrack, RoomEvent, TrackKind, TrackSource};
use livekit::track::VideoQuality;
use livekit::webrtc::prelude::{BoxVideoFrame, VideoFormatType, VideoRotation};
use livekit::webrtc::video_frame::VideoBuffer;
use livekit::webrtc::video_frame::native::VideoFrameBufferExt;
use livekit::webrtc::video_stream::native::NativeVideoStream;
use tokio::sync::broadcast;
use tokio::task::JoinHandle;

use crate::audio::WatchedScreens;
use crate::calls::{Call, is_listener};

/// A decoded frame: RGBA, 4 bytes a pixel, rows one after the other.
#[derive(Clone, PartialEq, Eq)]
pub struct Frame {
    pub width: u32,
    pub height: u32,
    /// Clockwise degrees to turn it to be upright, as a phone's camera sends
    /// it: 0, 90, 180 or 270.
    pub rotation: u32,
    pub rgba: Vec<u8>,
}

impl std::fmt::Debug for Frame {
    fn fmt(&self, f: &mut std::fmt::Formatter<'_>) -> std::fmt::Result {
        write!(f, "Frame({}x{}, {}°)", self.width, self.height, self.rotation)
    }
}

impl Frame {
    /// The pixel at `(x, y)`, as `[r, g, b, a]`.
    pub fn pixel(&self, x: u32, y: u32) -> [u8; 4] {
        let at = ((y * self.width + x) * 4) as usize;
        self.rgba[at..at + 4].try_into().unwrap()
    }
}

/// `frame` as RGBA.
pub fn to_rgba(frame: &BoxVideoFrame) -> Frame {
    let buffer = frame.buffer.as_ref();
    let (width, height) = (buffer.width(), buffer.height());
    let mut rgba = vec![0u8; (width * height * 4) as usize];
    // libyuv names formats by the 32-bit word: its ABGR is R, G, B, A in memory.
    buffer.to_i420().to_argb(VideoFormatType::ABGR, &mut rgba, width * 4, width as i32, height as i32);
    let rotation = match frame.rotation {
        VideoRotation::VideoRotation0 => 0,
        VideoRotation::VideoRotation90 => 90,
        VideoRotation::VideoRotation180 => 180,
        VideoRotation::VideoRotation270 => 270,
    };
    Frame { width, height, rotation, rgba }
}

/// A camera or screen someone shares in a call.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct Video {
    /// Their participant, `@user:server:DEVICE`.
    pub identity: String,
    pub track_sid: String,
    /// A screen, rather than a camera.
    pub screen: bool,
    /// Not end-to-end encrypted in a call that is: a stream from OBS, which
    /// comes in through the server.
    pub unencrypted: bool,
}

/// How many watch each video, by track; the others are turned off at the
/// server so they cost nothing. Whose screens are among them, for the mixer
/// to play their sound.
#[derive(Default, Clone)]
pub(crate) struct Watched {
    tracks: Arc<Mutex<HashMap<String, usize>>>,
    pub(crate) screens: WatchedScreens,
    /// Screens watched, kept for clips ([`crate::clips`]).
    pub(crate) clips: crate::clips::Recorders,
    /// How tall each video is shown, in pixels, by track and by who shows
    /// it, and the quality last asked of the server for it.
    shown: Arc<Mutex<HashMap<String, Shown>>>,
}

#[derive(Default)]
struct Shown {
    heights: HashMap<u64, u32>,
    asked: Option<VideoQuality>,
}

/// Which of a camera's sizes (LiveKit sends 180, 360 and 720 or so lines)
/// to get for showing it `height` pixels tall: the smallest that's sharp
/// there, or the biggest while it isn't known.
pub fn quality_for(height: Option<u32>) -> VideoQuality {
    match height {
        Some(h) if h <= 200 => VideoQuality::Low,
        Some(h) if h <= 400 => VideoQuality::Medium,
        _ => VideoQuality::High,
    }
}

impl Watched {
    fn is_watched(&self, sid: &str) -> bool {
        self.tracks.lock().unwrap().get(sid).is_some_and(|n| *n > 0)
    }

    fn add(&self, sid: &str) {
        *self.tracks.lock().unwrap().entry(sid.to_owned()).or_default() += 1;
    }

    /// One fewer watching; true when nobody is left.
    fn remove(&self, sid: &str) -> bool {
        let mut watched = self.tracks.lock().unwrap();
        let left = watched.get_mut(sid).map(|n| {
            *n = n.saturating_sub(1);
            *n
        });
        if left == Some(0) {
            watched.remove(sid);
        }
        left.is_none_or(|n| n == 0)
    }

    /// `watch` shows `sid` `height` pixels tall now, or no longer (None).
    fn show_at(&self, sid: &str, watch: u64, height: Option<u32>) {
        let mut shown = self.shown.lock().unwrap();
        let entry = shown.entry(sid.to_owned()).or_default();
        match height {
            Some(h) => entry.heights.insert(watch, h),
            None => entry.heights.remove(&watch),
        };
        if entry.heights.is_empty() && height.is_none() {
            shown.remove(sid);
        }
    }

    /// Asks the server for the size of `publication` its tallest showing
    /// needs, where it's sent at several (a camera), when that's changed.
    fn ask_size(&self, publication: &RemoteTrackPublication) {
        if !publication.simulcasted() {
            return;
        }
        let sid = publication.sid().to_string();
        let mut shown = self.shown.lock().unwrap();
        let Some(entry) = shown.get_mut(&sid) else { return };
        let mut quality = quality_for(entry.heights.values().max().copied());
        // Data saver: the smallest, however big it's shown.
        if crate::data_saver::on() {
            quality = VideoQuality::Low;
        }
        if entry.asked != Some(quality) {
            entry.asked = Some(quality);
            drop(shown);
            tracing::debug!("{sid} asked for at {quality:?}");
            publication.set_video_quality(quality);
        }
    }

    /// A video just subscribed to: off unless it's watched.
    pub(crate) fn subscribed(&self, publication: &RemoteTrackPublication) {
        if publication.kind() == TrackKind::Video && !self.is_watched(&publication.sid().to_string()) {
            publication.set_enabled(false);
        }
    }
}

/// Watching a video: frames go to the callback until this is dropped.
pub struct Watching {
    sid: String,
    /// Telling this from others watching the same video.
    id: u64,
    watched: Watched,
    publication: Arc<Mutex<Option<RemoteTrackPublication>>>,
    /// Whose screen it is, once found, when it's a screen.
    screen_of: Arc<Mutex<Option<String>>>,
    /// Its recorder for clips, and whether this feeds it frames.
    recording: Arc<Mutex<Option<crate::clips::Feeding>>>,
    task: JoinHandle<()>,
}

impl Drop for Watching {
    fn drop(&mut self) {
        self.task.abort();
        self.watched.show_at(&self.sid, self.id, None);
        if let Some(publication) = self.publication.lock().unwrap().as_ref() {
            self.watched.ask_size(publication);
        }
        if let Some(participant) = self.screen_of.lock().unwrap().take() {
            self.watched.screens.remove(&participant);
            if let Some(held) = self.recording.lock().unwrap().take() {
                self.watched.clips.stop(&participant, held);
            }
        }
        if self.watched.remove(&self.sid)
            && let Some(publication) = self.publication.lock().unwrap().as_ref()
        {
            publication.set_enabled(false);
        }
    }
}

impl Watching {
    /// It's shown `height` pixels tall now: a camera's sent at the size
    /// that's sharp there, not bigger, as Discord's, so a small tile costs
    /// a small picture's bits.
    pub fn show_at(&self, height: u32) {
        self.watched.show_at(&self.sid, self.id, Some(height));
        if let Some(publication) = self.publication.lock().unwrap().as_ref() {
            self.watched.ask_size(publication);
        }
    }
}

static WATCHES: AtomicU64 = AtomicU64::new(1);

impl Call {
    /// Whether `participant`'s screen is watched, so its sound is heard.
    pub fn hearing_screen(&self, participant: &str) -> bool {
        self.watched.screens.contains(participant)
    }

    /// The cameras and screens shared in the call now, but for muted ones.
    pub fn videos(&self) -> Vec<Video> {
        use livekit::e2ee::EncryptionType;
        let encrypts = self.encrypts();
        let mut videos: Vec<Video> = self
            .livekit()
            .remote_participants()
            .values()
            .filter(|p| !is_listener(&p.identity().0))
            .flat_map(|p| {
                let identity = p.identity().0;
                p.track_publications()
                    .into_values()
                    .filter(|t| t.kind() == TrackKind::Video && !t.is_muted())
                    .map(move |t| Video {
                        identity: identity.clone(),
                        track_sid: t.sid().to_string(),
                        screen: crate::calls::source_of(&identity, t.source()) == TrackSource::Screenshare,
                        unencrypted: encrypts && t.encryption_type() == EncryptionType::None,
                    })
            })
            .collect();
        videos.sort_by(|a, b| (&a.identity, a.screen, &a.track_sid).cmp(&(&b.identity, b.screen, &b.track_sid)));
        videos
    }

    /// Watches the video `track_sid`, handing every frame to `on_frame`
    /// until the [`Watching`] is dropped.
    pub fn watch_video(&self, track_sid: &str, mut on_frame: impl FnMut(Frame) + Send + 'static) -> Watching {
        let watched = self.watched.clone();
        watched.add(track_sid);
        let id = WATCHES.fetch_add(1, Ordering::Relaxed);
        let asking = watched.clone();
        let publication = Arc::new(Mutex::new(None));
        let found = publication.clone();
        let screen_of = Arc::new(Mutex::new(None));
        let screen_found = screen_of.clone();
        let screens = watched.screens.clone();
        let recording = Arc::new(Mutex::new(None));
        // A screen's sound is heard from when it's found until it's no longer watched.
        let hear = move |participant: &str, publication: &RemoteTrackPublication| {
            if crate::calls::source_of(participant, publication.source()) == TrackSource::Screenshare {
                screens.add(participant);
                *screen_found.lock().unwrap() = Some(participant.to_owned());
            }
        };
        // And kept for clips, while they're on.
        let feeding = recording.clone();
        let clipping = watched.clips.clone();
        let screen_known = screen_of.clone();
        let mut events = self.events();
        let livekit_participants = self.livekit().remote_participants();
        let sid = track_sid.to_owned();
        let task = tokio::spawn(async move {
            let lookup = |participants: &HashMap<_, livekit::prelude::RemoteParticipant>| {
                participants.values().find_map(|p| {
                    let found = p.track_publications().into_values().find(|t| t.sid().to_string() == sid)?;
                    Some((p.identity().0, found))
                })
            };
            let mut track: Option<RemoteVideoTrack> = None;
            let mut heard = false;
            if let Some((participant, publication)) = lookup(&livekit_participants) {
                hear(&participant, &publication);
                heard = true;
                publication.set_enabled(true);
                if let Some(RemoteTrack::Video(t)) = publication.track() {
                    track = Some(t);
                }
                // Kept first, so a height given meanwhile asks too.
                *found.lock().unwrap() = Some(publication.clone());
                asking.ask_size(&publication);
            }
            // Not subscribed yet: wait for it.
            while track.is_none() {
                match events.recv().await {
                    Ok(RoomEvent::TrackSubscribed {
                        track: RemoteTrack::Video(t),
                        publication,
                        participant,
                    }) if publication.sid().to_string() == sid => {
                        if !heard {
                            hear(&participant.identity().0, &publication);
                        }
                        publication.set_enabled(true);
                        *found.lock().unwrap() = Some(publication.clone());
                        asking.ask_size(&publication);
                        track = Some(t);
                    }
                    Ok(_) | Err(broadcast::error::RecvError::Lagged(_)) => {}
                    Err(broadcast::error::RecvError::Closed) => return,
                }
            }
            let mut stream = NativeVideoStream::new(track.unwrap().rtc_track());
            while let Some(frame) = stream.next().await {
                let screen = screen_known.lock().unwrap().clone();
                if let Some(screen) = screen
                    && let Some(recorder) = clipping.feed(&screen, &mut feeding.lock().unwrap())
                {
                    let i420 = frame.buffer.to_i420();
                    let (y, u, v) = i420.data();
                    let (ys, us, vs) = i420.strides();
                    let (w, h) = (VideoBuffer::width(&i420), VideoBuffer::height(&i420));
                    recorder.frame(w, h, y, ys, u, us, v, vs);
                }
                on_frame(to_rgba(&frame));
            }
        });
        Watching {
            sid: track_sid.to_owned(),
            id,
            watched,
            publication,
            screen_of,
            recording,
            task,
        }
    }
}
