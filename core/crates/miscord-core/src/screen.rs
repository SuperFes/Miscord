//! Sharing our screen in a call, as Discord's Share Your Screen. On Linux
//! it's captured here with WebRTC's own capturer: on Wayland the desktop's
//! portal asks which screen or window, and PipeWire hands over its
//! pictures; on X11 and Windows we list the screens and windows to pick
//! from ourselves, with a picture of each. On Android MediaProjection
//! hands them in, through the bridge. Either way they go through a
//! [Feed], as the camera's do.

use livekit::webrtc::prelude::I420Buffer;

use crate::audio::{FRAME, RATE};
use crate::calls::Call;
use crate::camera::{Feed, Kind, publish, unpublish};
use crate::session::Result;

/// The biggest a shared screen is sent, as Discord's best: 1080p.
pub const MAX: (u32, u32) = (1920, 1080);

impl Call {
    /// Shares `feed` in the call as our screen; one already shared is
    /// replaced.
    pub async fn share_screen(&self, feed: &Feed) -> Result<()> {
        self.stop_screen().await;
        let sent = publish(self, feed, Kind::Screen).await?;
        *self.screen.lock().unwrap() = Some(sent);
        Ok(())
    }

    /// Takes our screen out of the call.
    pub async fn stop_screen(&self) {
        let sent = self.screen.lock().unwrap().take();
        unpublish(self, sent).await;
    }

    /// Whether our screen is shared in the call.
    pub fn sharing_screen(&self) -> bool {
        self.screen.lock().unwrap().is_some()
    }

    /// Sends `which` apps' sound with our screen, in place of any sent;
    /// `None` sends none.
    #[cfg(target_os = "linux")]
    pub async fn share_screen_sound(&self, which: Option<crate::audio_devices::AppSound>) -> Result<()> {
        self.stop_screen_sound().await;
        let Some(which) = which else { return Ok(()) };
        let (frames, received) = tokio::sync::mpsc::unbounded_channel();
        let capture = crate::audio_devices::record_apps(which, move |frame| {
            let _ = frames.send(*frame);
        })?;
        self.share_sound(received, Box::new(capture)).await
    }

    /// Sends `frames` as our screen's sound, in place of any sent, keeping
    /// `capture`, whatever records them, until it's taken out: as Android
    /// records the phone's sound itself.
    pub async fn share_sound(
        &self,
        frames: tokio::sync::mpsc::UnboundedReceiver<[i16; FRAME]>,
        capture: Box<dyn Send + Sync>,
    ) -> Result<()> {
        self.stop_screen_sound().await;
        let sent = publish_sound(self, frames, capture).await?;
        *self.screen_sound.lock().unwrap() = Some(sent);
        Ok(())
    }

    /// Takes the sound with our screen out of the call.
    pub async fn stop_screen_sound(&self) {
        let Some(sent) = self.screen_sound.lock().unwrap().take() else { return };
        sent.task.abort();
        drop(sent.capture);
        if let Err(e) = self.livekit().local_participant().unpublish_track(&sent.track.sid()).await {
            tracing::debug!("couldn't take the screen's sound out of the call: {e}");
        }
    }
}

/// Sound sent with our screen: its track, what feeds it, and what captures.
pub(crate) struct SentSound {
    track: livekit::prelude::LocalAudioTrack,
    task: tokio::task::JoinHandle<()>,
    capture: Box<dyn Send + Sync>,
}

/// Sends `frames` in `call` as our screen's sound, keeping `capture`.
async fn publish_sound(
    call: &Call,
    mut frames: tokio::sync::mpsc::UnboundedReceiver<[i16; FRAME]>,
    capture: Box<dyn Send + Sync>,
) -> Result<SentSound> {
    use livekit::options::{AudioEncoding, TrackPublishOptions};
    use livekit::prelude::{LocalAudioTrack, LocalTrack, TrackSource};
    use livekit::webrtc::audio_frame::AudioFrame;
    use livekit::webrtc::audio_source::native::NativeAudioSource;
    use livekit::webrtc::audio_source::{AudioSourceOptions, RtcAudioSource};

    // Sound as it is: music and games, not a voice to clean up.
    let options = AudioSourceOptions {
        echo_cancellation: false,
        noise_suppression: false,
        auto_gain_control: false,
    };
    let source = NativeAudioSource::new(options, RATE, 1, 0);
    let track = LocalAudioTrack::create_audio_track("screen-audio", RtcAudioSource::Native(source.clone()));
    let options = TrackPublishOptions {
        source: TrackSource::ScreenshareAudio,
        audio_encoding: Some(AudioEncoding { max_bitrate: 96_000 }),
        ..Default::default()
    };
    call.livekit()
        .local_participant()
        .publish_track(LocalTrack::Audio(track.clone()), options)
        .await
        .map_err(|e| crate::session::Error::Media(format!("can't send the screen's sound: {e}")))?;
    let task = tokio::spawn(async move {
        while let Some(samples) = frames.recv().await {
            let frame = AudioFrame {
                data: samples.to_vec().into(),
                sample_rate: RATE,
                num_channels: 1,
                samples_per_channel: FRAME as u32,
            };
            if source.capture_frame(&frame).await.is_err() {
                break;
            }
        }
    });
    Ok(SentSound { track, task, capture })
}

/// `width`×`height` made to fit within [MAX], turned to suit a phone held
/// upright, keeping its shape, with even sides as encoders like.
pub fn fit(width: u32, height: u32) -> (u32, u32) {
    let (most_wide, most_high) = if height > width { (MAX.1, MAX.0) } else { MAX };
    let scale = f64::min(1.0, f64::min(most_wide as f64 / width as f64, most_high as f64 / height as f64));
    let even = |side: u32| ((side as f64 * scale) as u32 & !1).max(2);
    (even(width), even(height))
}

/// The order of a captured picture's bytes.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum Order {
    /// WebRTC's capturer's.
    Bgra,
    /// Android's.
    Rgba,
}

/// A picture, rows `stride` bytes apart, as I420 to send, made to [fit].
pub fn to_i420(data: &[u8], width: u32, height: u32, stride: u32, order: Order) -> I420Buffer {
    use livekit::webrtc::native::yuv_helper::{abgr_to_i420, argb_to_i420};

    let mut buffer = I420Buffer::new(width, height);
    let (sy, su, sv) = buffer.strides();
    let (y, u, v) = buffer.data_mut();
    // libyuv names words: its ARGB is B, G, R, A in memory, ABGR R, G, B, A.
    let convert = match order {
        Order::Bgra => argb_to_i420,
        Order::Rgba => abgr_to_i420,
    };
    convert(data, stride, y, sy, u, su, v, sv, width as i32, height as i32);
    let (w, h) = fit(width, height);
    if (w, h) == (width, height) { buffer } else { buffer.scale(w as i32, h as i32) }
}

#[cfg(any(target_os = "linux", windows))]
pub use desktop::{Event, Sharing, Source, share, sources, thumbnail};

/// WebRTC's capturer: on Wayland through the desktop's portal, on X11 and
/// Windows the screen or window picked from [sources].
#[cfg(any(target_os = "linux", windows))]
mod desktop {
    use std::sync::atomic::{AtomicBool, Ordering};
    use std::sync::{Arc, Mutex};
    use std::time::{Duration, Instant};

    use livekit::webrtc::desktop_capturer::{
        CaptureError, DesktopCaptureSourceType, DesktopCapturer, DesktopCapturerOptions,
    };

    use crate::camera::Feed;
    use crate::session::{Error, Result};

    /// What happens to a [Sharing] by itself.
    #[derive(Debug, Clone, Copy, PartialEq, Eq)]
    pub enum Event {
        /// The first picture came: something was picked and is shared.
        Started,
        /// It ended: the portal was turned down, or the desktop stopped it.
        Ended,
    }

    /// Capturing the screen until dropped.
    pub struct Sharing {
        stop: Arc<AtomicBool>,
        thread: Option<std::thread::JoinHandle<()>>,
    }

    impl Drop for Sharing {
        fn drop(&mut self) {
            self.stop.store(true, Ordering::Relaxed);
            if let Some(thread) = self.thread.take() {
                let _ = thread.join();
            }
        }
    }

    /// As Discord streams.
    const FPS: u32 = 30;

    fn capturer(kind: DesktopCaptureSourceType) -> Option<DesktopCapturer> {
        let mut options = DesktopCapturerOptions::new(kind);
        options.set_include_cursor(true);
        DesktopCapturer::new(options)
    }

    /// A screen or window to share, from [sources].
    #[derive(Debug, Clone, PartialEq, Eq)]
    pub struct Source {
        pub window: bool,
        /// As WebRTC's capturer numbers it, for as long as it's there.
        pub id: u64,
        /// A window's title; a screen's is often empty.
        pub title: String,
    }

    fn kind(window: bool) -> DesktopCaptureSourceType {
        if window { DesktopCaptureSourceType::Window } else { DesktopCaptureSourceType::Screen }
    }

    /// Whether the desktop asks what to share itself, through its portal,
    /// as on Wayland.
    fn portal() -> bool {
        #[cfg(target_os = "linux")]
        return capturer(DesktopCaptureSourceType::Generic).is_some();
        #[cfg(not(target_os = "linux"))]
        false
    }

    /// The screens, then the windows, there are to share; none where the
    /// desktop asks itself, as on Wayland, where [share] is given none.
    pub fn sources() -> Vec<Source> {
        if portal() {
            return Vec::new();
        }
        let mut found = Vec::new();
        for window in [false, true] {
            let Some(capturer) = capturer(kind(window)) else { continue };
            for source in capturer.get_source_list() {
                let title = source.title();
                // Windows with no title are rarely what's meant: tool tips, helpers.
                if window && title.trim().is_empty() {
                    continue;
                }
                found.push(Source { window, id: source.id(), title });
            }
        }
        found
    }

    /// A picture of `source` as it is, at most `longest` pixels on its
    /// longer side, as a PNG; none when it's gone or shows nothing.
    pub fn thumbnail(source: &Source, longest: u32) -> Option<Vec<u8>> {
        let mut capturer = capturer(kind(source.window))?;
        let picked = capturer.get_source_list().into_iter().find(|s| s.id() == source.id)?;
        let shot: Arc<Mutex<Option<image::RgbaImage>>> = Arc::default();
        let into = shot.clone();
        capturer.start_capture(Some(picked), move |result| {
            let Ok(frame) = result else { return };
            let (width, height) = (frame.width(), frame.height());
            if width <= 0 || height <= 0 {
                return;
            }
            let (width, height, stride) = (width as u32, height as u32, frame.stride() as usize);
            let data = frame.data();
            let mut rgba = Vec::with_capacity((width * height * 4) as usize);
            for row in 0..height as usize {
                let Some(line) = data.get(row * stride..row * stride + width as usize * 4) else { return };
                for bgra in line.as_chunks::<4>().0 {
                    rgba.extend_from_slice(&[bgra[2], bgra[1], bgra[0], 255]);
                }
            }
            *into.lock().unwrap() = image::RgbaImage::from_raw(width, height, rgba);
        });
        // The first may not come at once, as a window's being found.
        for _ in 0..10 {
            capturer.capture_frame();
            if shot.lock().unwrap().is_some() {
                break;
            }
            std::thread::sleep(Duration::from_millis(30));
        }
        let full = shot.lock().unwrap().take()?;
        let scale = f64::min(1.0, longest as f64 / full.width().max(full.height()) as f64);
        let (w, h) = (
            ((full.width() as f64 * scale) as u32).max(1),
            ((full.height() as f64 * scale) as u32).max(1),
        );
        let small = image::imageops::thumbnail(&full, w, h);
        let mut png = Vec::new();
        small.write_to(&mut std::io::Cursor::new(&mut png), image::ImageFormat::Png).ok()?;
        Some(png)
    }

    /// Starts capturing the screen into `feed`: `source`, or on Wayland,
    /// where it's none, what the desktop asks to share first, which needs
    /// GLib's main loop running, as Flutter's GTK runs it; none elsewhere
    /// is the first screen. `on_event` hears when it starts and ends.
    pub fn share(
        feed: Feed,
        source: Option<Source>,
        on_event: impl FnMut(Event) + Send + 'static,
    ) -> Result<Sharing> {
        let stop = Arc::new(AtomicBool::new(false));
        let stopping = stop.clone();
        let (made, made_rx) = std::sync::mpsc::channel::<Result<()>>();
        let thread = std::thread::Builder::new()
            .name("screen".into())
            .spawn(move || {
                if let Some(wanted) = source {
                    let found = capturer(kind(wanted.window)).and_then(|capturer| {
                        let source = capturer.get_source_list().into_iter().find(|s| s.id() == wanted.id)?;
                        Some((capturer, source))
                    });
                    let Some((capturer, source)) = found else {
                        let what = if wanted.window { "That window" } else { "That screen" };
                        let _ = made.send(Err(Error::Media(format!("{what} isn't there any more"))));
                        return;
                    };
                    let _ = made.send(Ok(()));
                    return capture(capturer, Some(source), feed, stopping, on_event);
                }
                // On Wayland anything, through the portal; on X11 and Windows a screen.
                #[cfg(any(target_os = "macos", target_os = "linux"))]
                let generic = capturer(DesktopCaptureSourceType::Generic);
                // Windows has no portal: only screens and windows.
                #[cfg(not(any(target_os = "macos", target_os = "linux")))]
                let generic = None;
                let (capturer, source) = match generic {
                    Some(capturer) => (capturer, None),
                    None => match capturer(DesktopCaptureSourceType::Screen) {
                        Some(capturer) => {
                            let first = capturer.get_source_list().into_iter().next();
                            (capturer, first)
                        }
                        None => {
                            let _ = made.send(Err(Error::Media("the screen can't be shared here".into())));
                            return;
                        }
                    },
                };
                let _ = made.send(Ok(()));
                capture(capturer, source, feed, stopping, on_event);
            })
            .map_err(|e| Error::Media(format!("can't share the screen: {e}")))?;
        let sharing = Sharing { stop, thread: Some(thread) };
        match made_rx.recv() {
            Ok(Ok(())) => Ok(sharing),
            Ok(Err(e)) => Err(e),
            Err(_) => Err(Error::Media("can't share the screen".into())),
        }
    }

    /// Captures `source` into `feed` at [FPS] until `stopping`.
    fn capture(
        mut capturer: DesktopCapturer,
        source: Option<livekit::webrtc::desktop_capturer::CaptureSource>,
        feed: Feed,
        stopping: Arc<AtomicBool>,
        mut on_event: impl FnMut(Event),
    ) {
        // The callback runs within capture_frame, on this thread.
        let outcome = Arc::new(Mutex::new((0u64, false)));
        let seen = outcome.clone();
        capturer.start_capture(source, move |result| match result {
            Ok(frame) => {
                let (width, height) = (frame.width(), frame.height());
                if width <= 0 || height <= 0 {
                    return;
                }
                let (width, height) = (width as u32, height as u32);
                let buffer = super::to_i420(frame.data(), width, height, frame.stride(), super::Order::Bgra);
                feed.push(crate::camera::frame(buffer, 0));
                seen.lock().unwrap().0 += 1;
            }
            // Not yet, as while the portal is asking.
            Err(CaptureError::Temporary) => {}
            Err(CaptureError::Permanent) => seen.lock().unwrap().1 = true,
        });
        let tick = Duration::from_secs(1) / FPS;
        let mut next = Instant::now();
        let mut started = false;
        while !stopping.load(Ordering::Relaxed) {
            capturer.capture_frame();
            let (frames, ended) = *outcome.lock().unwrap();
            if ended {
                tracing::info!(frames, "screen sharing ended");
                on_event(Event::Ended);
                return;
            }
            if !started && frames > 0 {
                started = true;
                tracing::info!("screen shared");
                on_event(Event::Started);
            }
            next += tick;
            let now = Instant::now();
            match next.checked_duration_since(now) {
                Some(wait) => std::thread::sleep(wait),
                // Behind: no catching up.
                None => next = now,
            }
        }
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use livekit::webrtc::prelude::VideoBuffer;

    #[test]
    fn big_screens_are_sent_at_1080p_in_their_shape() {
        assert_eq!(fit(1920, 1080), (1920, 1080));
        assert_eq!(fit(1280, 720), (1280, 720));
        assert_eq!(fit(3840, 2160), (1920, 1080));
        // Ultrawide: as wide as it may be.
        assert_eq!(fit(3440, 1440), (1920, 802));
        // A phone held upright: as 1080p turned.
        assert_eq!(fit(1080, 2400), (864, 1920));
        assert_eq!(fit(1000, 2000), (960, 1920));
        // Odd sides become even.
        assert_eq!(fit(801, 601), (800, 600));
    }

    #[test]
    fn captured_pictures_become_frames_to_send() {
        // Blue, as BGRA, with rows padded past the picture.
        let (w, h, stride) = (4u32, 2u32, 24u32);
        let mut data = vec![0u8; (stride * h) as usize];
        for row in 0..h {
            for x in 0..w {
                let at = (row * stride + x * 4) as usize;
                data[at..at + 4].copy_from_slice(&[255, 0, 0, 255]);
            }
        }
        let buffer = to_i420(&data, w, h, stride, Order::Bgra);
        assert_eq!((buffer.width(), buffer.height()), (4, 2));
        let shown = crate::camera::to_rgba(&crate::camera::frame(buffer, 0));
        let [r, g, b, _] = shown.pixel(1, 1);
        assert!(r < 40 && g < 40 && b > 210, "{r} {g} {b}");
        // The same bytes from Android are red.
        let shown = crate::camera::to_rgba(&crate::camera::frame(to_i420(&data, w, h, stride, Order::Rgba), 0));
        let [r, g, b, _] = shown.pixel(1, 1);
        assert!(r > 210 && g < 40 && b < 40, "{r} {g} {b}");

        let big = vec![0u8; 3840 * 2160 * 4];
        let buffer = to_i420(&big, 3840, 2160, 3840 * 4, Order::Bgra);
        assert_eq!((buffer.width(), buffer.height()), (1920, 1080));
    }
}
