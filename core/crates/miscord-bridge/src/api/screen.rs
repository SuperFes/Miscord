//! Sharing our screen: capturing it, and seeing what we share. It's sent
//! in a call with [crate::api::calls::MiscordClient::set_screen]. On
//! Android the app's MediaProjection code captures and hands the frames
//! in; these only show them.

#[cfg(any(target_os = "linux", windows))]
use std::sync::atomic::{AtomicU64, Ordering};
#[cfg(any(target_os = "linux", windows))]
use std::sync::{LazyLock, Mutex};

use flutter_rust_bridge::frb;

use crate::api::calls::VideoSize;
use crate::frb_generated::StreamSink;
use crate::video::SCREEN;

/// What happens to the screen being captured.
#[derive(Debug, Clone, PartialEq, Eq)]
pub enum ScreenEvent {
    /// Something was picked and is being captured.
    Started,
    /// It ended by itself: nothing was picked, or the desktop stopped it.
    Ended,
    /// It couldn't start.
    Failed { reason: String },
}

/// An app playing sound, which can be shared with the screen.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct SoundApp {
    pub name: String,
}

/// Whose sound goes with the screen.
#[derive(Debug, Clone, PartialEq, Eq)]
pub enum ScreenSound {
    None,
    /// Every app's but ours.
    Everything,
    /// One app's, by [SoundApp::name].
    App { name: String },
}

/// The apps playing sound, to share one's with the screen; none where
/// that can't be done.
pub fn sound_apps() -> Vec<SoundApp> {
    #[cfg(target_os = "linux")]
    {
        match miscord_core::audio_devices::playing_apps() {
            Ok(apps) => apps.into_iter().map(|a| SoundApp { name: a.name }).collect(),
            Err(e) => {
                tracing::debug!("no apps' sound: {e}");
                Vec::new()
            }
        }
    }
    #[cfg(not(target_os = "linux"))]
    Vec::new()
}

/// A screen or window to share, where Miscord asks which (X11 and
/// Windows; on Wayland the desktop asks itself).
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct ShareSource {
    pub window: bool,
    pub id: u64,
    pub title: String,
}

/// The screens, then the windows, there are to share; none where the
/// desktop asks itself (Wayland) or the app captures (Android).
pub fn share_sources() -> Vec<ShareSource> {
    #[cfg(any(target_os = "linux", windows))]
    {
        miscord_core::screen::sources()
            .into_iter()
            .map(|s| ShareSource { window: s.window, id: s.id, title: s.title })
            .collect()
    }
    #[cfg(not(any(target_os = "linux", windows)))]
    Vec::new()
}

/// A picture of `source` as it is now, as a PNG at most `longest` pixels
/// on its longer side; none when it's gone.
pub fn share_source_picture(source: ShareSource, longest: u32) -> Option<Vec<u8>> {
    #[cfg(any(target_os = "linux", windows))]
    {
        miscord_core::screen::thumbnail(&core_source(source), longest)
    }
    #[cfg(not(any(target_os = "linux", windows)))]
    {
        let _ = (source, longest);
        None
    }
}

#[cfg(any(target_os = "linux", windows))]
fn core_source(s: ShareSource) -> miscord_core::screen::Source {
    miscord_core::screen::Source { window: s.window, id: s.id, title: s.title }
}

/// Capturing, on Linux and Windows, with the number it was started as: frames go to
/// [SCREEN] until it's dropped.
#[cfg(any(target_os = "linux", windows))]
static SHARING: LazyLock<Mutex<Option<(u64, miscord_core::screen::Sharing)>>> = LazyLock::new(Default::default);
#[cfg(any(target_os = "linux", windows))]
static STARTS: AtomicU64 = AtomicU64::new(0);

/// Starts capturing `source`, from [share_sources], in place of any
/// being captured. On Wayland, with none, the desktop asks what to share
/// first. `events` hears when it starts and ends; on Android the app
/// captures and this does nothing.
#[frb(sync)]
pub fn capture_screen(source: Option<ShareSource>, events: StreamSink<ScreenEvent>) {
    #[cfg(any(target_os = "linux", windows))]
    {
        use miscord_core::screen::Event;

        stop_capturing_screen();
        let number = STARTS.fetch_add(1, Ordering::Relaxed) + 1;
        let sink = events.clone();
        let started = miscord_core::screen::share(SCREEN.clone(), source.map(core_source), move |event| match event {
            Event::Started => {
                let _ = sink.add(ScreenEvent::Started);
            }
            Event::Ended => {
                let _ = sink.add(ScreenEvent::Ended);
                // Let go of, unless another's started since. Not here: this
                // is its thread, which dropping it waits for.
                std::thread::spawn(move || {
                    let mut sharing = SHARING.lock().unwrap();
                    if sharing.as_ref().is_some_and(|(n, _)| *n == number) {
                        let ended = sharing.take();
                        drop(sharing);
                        drop(ended);
                    }
                });
            }
        });
        match started {
            Ok(sharing) => *SHARING.lock().unwrap() = Some((number, sharing)),
            Err(e) => {
                let _ = events.add(ScreenEvent::Failed { reason: e.to_string() });
            }
        }
    }
    #[cfg(not(any(target_os = "linux", windows)))]
    {
        #[cfg(not(target_os = "android"))]
        let _ = events.add(ScreenEvent::Failed {
            reason: "Screens can't be shared on this device yet".into(),
        });
        #[cfg(target_os = "android")]
        let _ = events;
        let _ = source;
    }
}

/// Shares screens from now on at `height` (0 for the source's own) and
/// `fps`, as picked in Go Live; a screen already shared changes its size
/// and smoothness at once, and its bitrate when it's next shared.
#[frb(sync)]
pub fn set_go_live(height: u32, fps: u32) {
    miscord_core::screen::set_go_live(miscord_core::screen::GoLive { height, fps });
}

/// Stops capturing the screen.
#[frb(sync)]
pub fn stop_capturing_screen() {
    #[cfg(any(target_os = "linux", windows))]
    {
        // Let go of elsewhere: this may be GTK's thread, which the
        // portal's goodbyes might wait on.
        if let Some(old) = SHARING.lock().unwrap().take() {
            std::thread::spawn(move || drop(old));
        }
    }
}

/// Shows what we're sharing on `view`, replacing what it showed. `sizes`
/// hears its frames' size whenever it changes.
#[frb(sync)]
pub fn show_screen(view: u64, sizes: StreamSink<VideoSize>) {
    crate::video::show_own(&SCREEN, view, sizes);
}
