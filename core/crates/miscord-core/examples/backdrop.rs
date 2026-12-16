//! Puts a backdrop behind whoever's in a photo, as the camera's frames
//! get it, to see how it looks and how long it takes:
//!
//!     cargo run --release -p miscord-core --example backdrop -- <photo> <out folder> [degrees]
//!
//! Writes blur.png and each built-in picture's, upright. With degrees, the
//! photo is stored turned as a phone's camera sends it, to try that too.

use std::time::Instant;

use miscord_core::camera::{CameraFrame, Feed, frame, to_rgba};
use miscord_core::camera_backdrop::{BUILT_IN, Backdrop, built_in};
use miscord_core::screen::{Order, to_i420};

fn main() {
    let args: Vec<String> = std::env::args().collect();
    let (photo, out) = (&args[1], &args[2]);
    let degrees: u32 = args.get(3).map_or(0, |d| d.parse().unwrap());
    let photo = image::open(photo)
        .unwrap()
        .resize_exact(1280, 720, image::imageops::FilterType::Triangle);
    // Stored turned the other way, to be turned `degrees` clockwise upright.
    let stored = match degrees {
        90 => photo.rotate270(),
        180 => photo.rotate180(),
        270 => photo.rotate90(),
        _ => photo,
    }
    .to_rgba8();
    let buffer = to_i420(
        stored.as_raw(),
        stored.width(),
        stored.height(),
        stored.width() * 4,
        Order::Rgba,
    );
    let camera: CameraFrame = frame(buffer, degrees);
    let mut backdrops = vec![("blur".to_owned(), Backdrop::Blur)];
    for name in BUILT_IN {
        backdrops.push((
            name.to_owned(),
            Backdrop::Picture(std::sync::Arc::new(built_in(name).unwrap())),
        ));
    }
    for (name, backdrop) in backdrops {
        let feed = Feed::default();
        feed.set_backdrop(Some(backdrop));
        let shot = std::sync::Arc::new(std::sync::Mutex::new(None));
        let into = shot.clone();
        let _watch = feed.watch(move |f| *into.lock().unwrap() = Some(to_rgba(f)));
        let start = Instant::now();
        for _ in 0..10 {
            feed.push_ref(&camera);
        }
        println!("{name}: {:?} a frame", start.elapsed() / 10);
        let f = shot.lock().unwrap().take().unwrap();
        let picture = image::RgbaImage::from_raw(f.width, f.height, f.rgba).unwrap();
        let upright = match f.rotation {
            90 => image::imageops::rotate90(&picture),
            180 => image::imageops::rotate180(&picture),
            270 => image::imageops::rotate270(&picture),
            _ => picture,
        };
        upright.save(format!("{out}/{name}.png")).unwrap();
    }
}
