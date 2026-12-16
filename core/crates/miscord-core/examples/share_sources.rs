//! Lists what can be shared, with a picture of each, as the picker shows
//! them on X11 and Windows:
//!
//!     cargo run -p miscord-core --example share_sources -- <folder for the pictures>
//!
//! Then shares the last for two seconds, saying whether it started.

// WebRTC's portal code takes GLib's from the program, as GTK brings them to the app.
#[cfg(target_os = "linux")]
#[link(name = "glib-2.0")]
#[link(name = "gobject-2.0")]
#[link(name = "gio-2.0")]
unsafe extern "C" {}

fn main() {
    let folder = std::env::args().nth(1).unwrap_or_else(|| ".".into());
    let sources = miscord_core::screen::sources();
    if sources.is_empty() {
        println!("nothing to list: the desktop asks itself, as on Wayland");
    }
    for (i, source) in sources.iter().enumerate() {
        let kind = if source.window { "window" } else { "screen" };
        let picture = miscord_core::screen::thumbnail(source, 320);
        let saved = picture.map(|png| {
            let path = format!("{folder}/{i}-{kind}.png");
            std::fs::write(&path, &png).unwrap();
            format!("{} bytes in {path}", png.len())
        });
        println!(
            "{kind} {} {:?}: {}",
            source.id,
            source.title,
            saved.unwrap_or_else(|| "no picture".into())
        );
    }
    let Some(last) = sources.last().cloned() else { return };
    let (tx, rx) = std::sync::mpsc::channel();
    let sharing = miscord_core::screen::share(miscord_core::camera::Feed::default(), Some(last.clone()), move |e| {
        let _ = tx.send(e);
    });
    match sharing {
        Ok(_sharing) => match rx.recv_timeout(std::time::Duration::from_secs(2)) {
            Ok(event) => println!("sharing {:?}: {event:?}", last.title),
            Err(_) => println!("sharing {:?}: nothing in two seconds", last.title),
        },
        Err(e) => println!("sharing {:?} failed: {e}", last.title),
    }
    let gone = miscord_core::screen::Source { id: 999_999, ..last };
    match miscord_core::screen::share(miscord_core::camera::Feed::default(), Some(gone), |_| {}) {
        Ok(_) => println!("a closed window shared?"),
        Err(e) => println!("a closed window: {e}"),
    }
}
