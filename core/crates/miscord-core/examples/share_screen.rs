//! Shares the screen into nowhere, to see Linux's capture work or fail on
//! its own, outside the app and any call:
//!
//!     PIPEWIRE_DEBUG=3 cargo run -p miscord-core --example share_screen
//!
//! On Wayland the desktop asks what to share. Counts the frames that come
//! for up to 20 seconds and says how it ended. Runs GLib's main loop on
//! the main thread, as Flutter's GTK does in the app, for the portal.

use std::sync::atomic::{AtomicBool, Ordering};
use std::sync::Arc;
use std::time::{Duration, Instant};

use miscord_core::camera::Feed;
use miscord_core::screen::{Event, share};

unsafe extern "C" {
    fn g_main_context_iteration(context: *mut std::ffi::c_void, may_block: i32) -> i32;
}

// WebRTC's portal code takes GLib's from the program, as GTK brings them to the app.
#[link(name = "glib-2.0")]
#[link(name = "gobject-2.0")]
#[link(name = "gio-2.0")]
unsafe extern "C" {}

fn main() -> Result<(), Box<dyn std::error::Error>> {
    tracing_subscriber::fmt()
        .with_env_filter(std::env::var("RUST_LOG").unwrap_or_else(|_| "info".into()))
        .init();
    let feed = Feed::default();
    let frames = feed.clone();
    let ended = Arc::new(AtomicBool::new(false));
    let ending = ended.clone();
    let _sharing = share(feed, None, move |event| {
        println!("event: {event:?}");
        if event == Event::Ended {
            ending.store(true, Ordering::Relaxed);
        }
    })?;
    let _ = frames;
    let until = Instant::now() + Duration::from_secs(20);
    while Instant::now() < until && !ended.load(Ordering::Relaxed) {
        // SAFETY: the default context, iterated on this thread alone.
        unsafe { g_main_context_iteration(std::ptr::null_mut(), 0) };
        std::thread::sleep(Duration::from_millis(5));
    }
    println!("{}", if ended.load(Ordering::Relaxed) { "ended" } else { "still going after 20 s" });
    Ok(())
}
