//! What goes along with a picture we send: a thumbnail for big ones, a
//! blurhash to show while it loads, and, if asked, a smaller copy instead
//! of the original.

use std::io::Cursor;

use image::{DynamicImage, ImageDecoder, ImageFormat, ImageReader};

/// Pictures bigger than this get a thumbnail, as Element makes them.
const THUMBNAIL: (u32, u32) = (800, 600);

/// The longest side of a smaller copy.
const COMPRESSED_SIDE: u32 = 2048;

/// Pictures over this many bytes, or bigger than [`COMPRESSED_SIDE`], are
/// worth a smaller copy.
const COMPRESS_OVER: usize = 1024 * 1024;

/// Pictures with more pixels than this aren't decoded at all: a thumbnail
/// isn't worth the memory.
const MAX_PIXELS: u64 = 100_000_000;

/// A picture as it will be sent.
pub struct Prepared {
    /// The bytes to send: the original, or a smaller copy.
    pub data: Vec<u8>,
    pub mime: mime::Mime,
    /// The file's name, its extension following a new format.
    pub filename: String,
    /// Upright, as it's shown.
    pub width: u32,
    pub height: u32,
    pub thumbnail: Option<Encoded>,
    pub blurhash: Option<String>,
}

/// An encoded picture and its size.
pub struct Encoded {
    pub data: Vec<u8>,
    pub mime: mime::Mime,
    pub width: u32,
    pub height: u32,
}

/// Decodes the picture in `data`, the right way up, or `None` when it
/// can't be (an unknown format, or too big to bother).
fn decode(data: &[u8]) -> Option<DynamicImage> {
    let (w, h) = imagesize::blob_size(data)
        .ok()
        .map(|s| (s.width as u64, s.height as u64))?;
    if w * h > MAX_PIXELS {
        return None;
    }
    let mut decoder = ImageReader::new(Cursor::new(data))
        .with_guessed_format()
        .ok()?
        .into_decoder()
        .ok()?;
    let orientation = decoder.orientation().ok();
    let mut picture = DynamicImage::from_decoder(decoder).ok()?;
    if let Some(orientation) = orientation {
        picture.apply_orientation(orientation);
    }
    Some(picture)
}

/// Encodes `picture` small: JPEG, or PNG when it's see-through.
fn encode(picture: &DynamicImage) -> Option<Encoded> {
    let mut data = Vec::new();
    let mime = if picture.color().has_alpha() {
        picture.write_to(&mut Cursor::new(&mut data), ImageFormat::Png).ok()?;
        mime::IMAGE_PNG
    } else {
        let rgb = DynamicImage::ImageRgb8(picture.to_rgb8());
        let mut encoder = image::codecs::jpeg::JpegEncoder::new_with_quality(&mut data, 85);
        encoder.encode_image(&rgb).ok()?;
        mime::IMAGE_JPEG
    };
    Some(Encoded {
        data,
        mime,
        width: picture.width(),
        height: picture.height(),
    })
}

/// A blurhash of `picture`, from a tiny copy: blurhashes are blurry anyway.
fn blurhash(picture: &DynamicImage) -> Option<String> {
    let tiny = picture.thumbnail(32, 32).to_rgba8();
    blurhash::encode(4, 3, tiny.width(), tiny.height(), tiny.as_raw()).ok()
}

/// What to send for the picture in `data`, called `filename`, of type
/// `mime`. With `compress`, a big still picture is sent as a smaller copy
/// when that's smaller, which also leaves its metadata (such as where a
/// photo was taken) behind. `None` when it can't be decoded: it's sent as
/// it is.
pub fn prepare(data: Vec<u8>, filename: String, mime: mime::Mime, compress: bool) -> Option<Prepared> {
    let picture = decode(&data)?;
    let animated = mime == mime::IMAGE_GIF || (mime.subtype() == "webp" && is_animated_webp(&data));
    let mut prepared = Prepared {
        width: picture.width(),
        height: picture.height(),
        thumbnail: None,
        blurhash: blurhash(&picture),
        data,
        mime,
        filename,
    };
    let big = picture.width().max(picture.height()) > COMPRESSED_SIDE;
    if compress && !animated && (big || prepared.data.len() > COMPRESS_OVER) {
        let smaller = if big {
            picture.thumbnail(COMPRESSED_SIDE, COMPRESSED_SIDE)
        } else {
            picture.clone()
        };
        if let Some(copy) = encode(&smaller).filter(|c| c.data.len() < prepared.data.len()) {
            prepared.filename = with_extension(&prepared.filename, &copy.mime);
            prepared.width = copy.width;
            prepared.height = copy.height;
            prepared.mime = copy.mime;
            prepared.data = copy.data;
        }
    }
    if prepared.width > THUMBNAIL.0 || prepared.height > THUMBNAIL.1 {
        prepared.thumbnail = encode(&picture.thumbnail(THUMBNAIL.0, THUMBNAIL.1));
    }
    Some(prepared)
}

/// A poster frame from a video, as sent beside it: its size and blurhash.
pub fn poster(data: &[u8]) -> Option<(Encoded, Option<String>)> {
    let picture = decode(data)?;
    let small = if picture.width() > THUMBNAIL.0 || picture.height() > THUMBNAIL.1 {
        picture.thumbnail(THUMBNAIL.0, THUMBNAIL.1)
    } else {
        picture
    };
    Some((encode(&small)?, blurhash(&small)))
}

/// Whether a WebP has an animation chunk.
fn is_animated_webp(data: &[u8]) -> bool {
    data.len() > 30 && &data[12..16] == b"VP8X" && data[20] & 0b10 != 0
}

/// `name` with the extension `mime` has.
fn with_extension(name: &str, mime: &mime::Mime) -> String {
    let ext = if *mime == mime::IMAGE_PNG { "png" } else { "jpg" };
    let stem = name.rsplit_once('.').map_or(name, |(stem, _)| stem);
    format!("{stem}.{ext}")
}

#[cfg(test)]
mod tests {
    use super::*;

    fn png(width: u32, height: u32) -> Vec<u8> {
        let picture = DynamicImage::ImageRgb8(image::RgbImage::from_fn(width, height, |x, y| {
            image::Rgb([(x % 256) as u8, (y % 256) as u8, ((x ^ y) % 256) as u8])
        }));
        let mut data = Vec::new();
        picture.write_to(&mut Cursor::new(&mut data), ImageFormat::Png).unwrap();
        data
    }

    #[test]
    fn small_pictures_get_a_blurhash_but_no_thumbnail() {
        let p = prepare(png(64, 48), "a.png".into(), mime::IMAGE_PNG, false).unwrap();
        assert_eq!((p.width, p.height, p.mime.clone()), (64, 48, mime::IMAGE_PNG));
        assert!(p.thumbnail.is_none());
        assert!(p.blurhash.is_some_and(|b| b.len() > 6));
    }

    #[test]
    fn big_pictures_get_a_thumbnail_that_fits() {
        let p = prepare(png(1600, 900), "wide.png".into(), mime::IMAGE_PNG, false).unwrap();
        let t = p.thumbnail.expect("a thumbnail");
        assert_eq!((t.width, t.height, t.mime), (800, 450, mime::IMAGE_JPEG));
        assert_eq!(p.filename, "wide.png", "the original is sent as it is");
    }

    #[test]
    fn compressing_sends_a_smaller_copy() {
        let original = png(3000, 2000);
        let size = original.len();
        let p = prepare(original, "huge.png".into(), mime::IMAGE_PNG, true).unwrap();
        assert_eq!((p.width, p.height), (2048, 1365));
        assert_eq!((p.mime.clone(), p.filename.as_str()), (mime::IMAGE_JPEG, "huge.jpg"));
        assert!(p.data.len() < size);
    }

    #[test]
    fn what_isnt_a_picture_is_left_alone() {
        assert!(prepare(b"not a picture".to_vec(), "x.png".into(), mime::IMAGE_PNG, true).is_none());
    }
}
