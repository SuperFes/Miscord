//! Pictures in whatever format they come: telling which it is from its
//! bytes, decoding it, and turning the ones the app can't draw itself
//! (AVIF, JPEG XL, TIFF and the rest) into PNG to show, cached. What's
//! saved or sent is always the original.

use std::borrow::Cow;
use std::collections::{HashMap, VecDeque};
use std::io::Cursor;
use std::sync::{Arc, Mutex};

use image::{DynamicImage, ImageDecoder, ImageFormat, ImageReader};
use imagesize::ImageType;

/// Pictures with more pixels than this aren't decoded at all.
const MAX_PIXELS: u64 = 100_000_000;

/// The longest side a picture converted to be shown is kept at, unless a
/// smaller one was asked for: a screen shows no more.
const SHOWN_SIDE: u32 = 4096;

/// What converted pictures may take in memory, all together.
const CACHE_BYTES: usize = 64 * 1024 * 1024;

/// A picture format, as its bytes say.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum Kind {
    Png,
    Jpeg,
    Gif,
    Webp,
    Bmp,
    Ico,
    Avif,
    Heic,
    Jxl,
    Tiff,
    Tga,
    Qoi,
    Pnm,
    Exr,
    Hdr,
    Dds,
    Farbfeld,
}

impl Kind {
    /// The format of the picture in `data`, if it's one.
    pub fn of(data: &[u8]) -> Option<Kind> {
        use imagesize::Compression;
        Some(match imagesize::image_type(data).ok()? {
            ImageType::Png => Kind::Png,
            ImageType::Jpeg => Kind::Jpeg,
            ImageType::Gif => Kind::Gif,
            ImageType::Webp => Kind::Webp,
            ImageType::Bmp => Kind::Bmp,
            ImageType::Ico => Kind::Ico,
            ImageType::Heif(Compression::Av1) => Kind::Avif,
            ImageType::Heif(Compression::Hevc) => Kind::Heic,
            ImageType::Heif(_) => return None,
            ImageType::Jxl => Kind::Jxl,
            ImageType::Tiff => Kind::Tiff,
            ImageType::Tga => Kind::Tga,
            ImageType::Qoi => Kind::Qoi,
            ImageType::Pnm => Kind::Pnm,
            ImageType::Exr => Kind::Exr,
            ImageType::Hdr => Kind::Hdr,
            ImageType::Dds(_) => Kind::Dds,
            ImageType::Farbfeld => Kind::Farbfeld,
            _ => return None,
        })
    }

    pub fn mime(self) -> mime::Mime {
        let name = match self {
            Kind::Png => return mime::IMAGE_PNG,
            Kind::Jpeg => return mime::IMAGE_JPEG,
            Kind::Gif => return mime::IMAGE_GIF,
            Kind::Bmp => return mime::IMAGE_BMP,
            Kind::Webp => "image/webp",
            Kind::Ico => "image/vnd.microsoft.icon",
            Kind::Avif => "image/avif",
            Kind::Heic => "image/heic",
            Kind::Jxl => "image/jxl",
            Kind::Tiff => "image/tiff",
            Kind::Tga => "image/x-tga",
            Kind::Qoi => "image/qoi",
            Kind::Pnm => "image/x-portable-anymap",
            Kind::Exr => "image/x-exr",
            Kind::Hdr => "image/vnd.radiance",
            Kind::Dds => "image/vnd-ms.dds",
            Kind::Farbfeld => "image/x-farbfeld",
        };
        name.parse().expect("a valid MIME type")
    }

    /// Whether the app draws it as it is (Flutter's own decoders).
    pub fn drawn_as_is(self) -> bool {
        matches!(
            self,
            Kind::Png | Kind::Jpeg | Kind::Gif | Kind::Webp | Kind::Bmp | Kind::Ico
        )
    }
}

/// The MIME type of the picture in `data`, from its bytes.
pub fn mime_of(data: &[u8]) -> Option<mime::Mime> {
    Kind::of(data).map(Kind::mime)
}

/// Decodes the picture in `data`, the right way up: any format [`Kind`]
/// knows, HEIC where the system can (see [`crate::heic`]). `None` when it
/// can't be, or it's too big to bother.
pub fn decode(data: &[u8]) -> Option<DynamicImage> {
    let size = imagesize::blob_size(data).ok()?;
    if size.width as u64 * size.height as u64 > MAX_PIXELS {
        return None;
    }
    match Kind::of(data)? {
        #[cfg(not(any(target_os = "ios", target_arch = "arm")))]
        Kind::Avif => decode_avif(data),
        // See Cargo.toml: rav1d and the calls' WebRTC can't both be in the
        // iOS build, so ImageIO decodes it there (iOS 16 on).
        #[cfg(target_os = "ios")]
        Kind::Avif => crate::heic::system_decode(data),
        // See Cargo.toml: rav1d needs nightly Rust on 32-bit ARM.
        #[cfg(target_arch = "arm")]
        Kind::Avif => None,
        Kind::Jxl => {
            let decoder = jxl_oxide::integration::JxlDecoder::new(Cursor::new(data)).ok()?;
            from_decoder(decoder)
        }
        Kind::Heic => crate::heic::decode(data),
        kind => {
            // TGA has no signature to guess it by, so it's named.
            let mut reader = ImageReader::new(Cursor::new(data));
            match kind {
                Kind::Tga => reader.set_format(ImageFormat::Tga),
                _ => reader = reader.with_guessed_format().ok()?,
            }
            from_decoder(reader.into_decoder().ok()?)
        }
    }
}

fn from_decoder(mut decoder: impl ImageDecoder) -> Option<DynamicImage> {
    let orientation = decoder.orientation().ok();
    let mut picture = DynamicImage::from_decoder(decoder).ok()?;
    if let Some(orientation) = orientation {
        picture.apply_orientation(orientation);
    }
    Some(picture)
}

#[cfg(not(any(target_os = "ios", target_arch = "arm")))]
fn decode_avif(data: &[u8]) -> Option<DynamicImage> {
    use avif_decode::Image;
    use image::{ImageBuffer, Luma, Rgb, Rgba};
    fn buffer<P: image::Pixel, T: Copy>(
        img: imgref::ImgVec<T>,
        flat: impl Fn(T) -> P,
    ) -> Option<ImageBuffer<P, Vec<P::Subpixel>>> {
        let (w, h) = (img.width() as u32, img.height() as u32);
        let mut out = ImageBuffer::new(w, h);
        for (y, row) in img.rows().enumerate() {
            for (x, px) in row.iter().enumerate() {
                out.put_pixel(x as u32, y as u32, flat(*px));
            }
        }
        Some(out)
    }
    let image = avif_decode::Decoder::from_avif(data).and_then(|d| d.to_image()).ok()?;
    Some(match image {
        Image::Rgb8(i) => DynamicImage::ImageRgb8(buffer(i, |p| Rgb([p.r, p.g, p.b]))?),
        Image::Rgb16(i) => DynamicImage::ImageRgb16(buffer(i, |p| Rgb([p.r, p.g, p.b]))?),
        Image::Rgba8(i) => DynamicImage::ImageRgba8(buffer(i, |p| Rgba([p.r, p.g, p.b, p.a]))?),
        Image::Rgba16(i) => DynamicImage::ImageRgba16(buffer(i, |p| Rgba([p.r, p.g, p.b, p.a]))?),
        Image::Gray8(i) => DynamicImage::ImageLuma8(buffer(i, |p| Luma([p.value()]))?),
        Image::Gray16(i) => DynamicImage::ImageLuma16(buffer(i, |p| Luma([p.value()]))?),
    })
}

/// The picture in `data` as the app can draw it: as it is when it can,
/// otherwise a PNG of it, no bigger than `max_side` (or [`SHOWN_SIDE`]).
/// Anything that isn't a picture, or can't be decoded, comes back as it
/// was, for the app to fail on as before.
pub fn drawable(data: &[u8], max_side: Option<u32>) -> Cow<'_, [u8]> {
    match Kind::of(data) {
        Some(kind) if !kind.drawn_as_is() => match to_png(data, max_side) {
            Some(png) => Cow::Owned(png),
            None => Cow::Borrowed(data),
        },
        _ => Cow::Borrowed(data),
    }
}

fn to_png(data: &[u8], max_side: Option<u32>) -> Option<Vec<u8>> {
    let picture = decode(data)?;
    let side = max_side.unwrap_or(SHOWN_SIDE).min(SHOWN_SIDE);
    let picture = if picture.width() > side || picture.height() > side {
        picture.thumbnail(side, side)
    } else {
        picture
    };
    // 8 bits a channel is all a screen shows; HDR and 16-bit pictures are
    // brought down to it.
    let picture = if picture.color().has_alpha() {
        DynamicImage::ImageRgba8(picture.to_rgba8())
    } else {
        DynamicImage::ImageRgb8(picture.to_rgb8())
    };
    let mut out = Vec::new();
    picture.write_to(&mut Cursor::new(&mut out), ImageFormat::Png).ok()?;
    Some(out)
}

/// A picture edited on the device, as RGBA rows `width` wide: a JPEG, or a
/// PNG where any of it is see-through, with nothing of the original's
/// metadata. With its extension.
pub fn encode_edited(rgba: Vec<u8>, width: u32, height: u32) -> Option<(Vec<u8>, &'static str)> {
    let picture = image::RgbaImage::from_raw(width, height, rgba)?;
    let clear = picture.pixels().any(|p| p[3] < 255);
    let mut out = Vec::new();
    if clear {
        DynamicImage::ImageRgba8(picture).write_to(&mut Cursor::new(&mut out), ImageFormat::Png).ok()?;
        return Some((out, "png"));
    }
    let rgb = DynamicImage::ImageRgba8(picture).to_rgb8();
    image::codecs::jpeg::JpegEncoder::new_with_quality(&mut out, 90).encode_image(&rgb).ok()?;
    Some((out, "jpg"))
}

/// A lossless WebP of the picture in `data`, for an emoji or sticker
/// whose own format other Matrix apps may not show; its first frame, if it
/// moves. `None` when it can't be decoded.
pub fn web_copy(data: &[u8]) -> Option<Vec<u8>> {
    let picture = decode(data)?;
    let picture = DynamicImage::ImageRgba8(picture.to_rgba8());
    let mut out = Vec::new();
    picture.write_to(&mut Cursor::new(&mut out), ImageFormat::WebP).ok()?;
    Some(out)
}

/// [`drawable`], off the async threads, remembered by `key` (what was
/// fetched, and at what size) so a picture is converted once.
pub async fn drawable_cached(key: String, data: Vec<u8>, max_side: Option<u32>) -> Vec<u8> {
    if Kind::of(&data).is_none_or(Kind::drawn_as_is) {
        return data;
    }
    if let Some(png) = CACHE.get(&key) {
        return png.to_vec();
    }
    let converted = tokio::task::spawn_blocking(move || match drawable(&data, max_side) {
        Cow::Owned(png) => Ok(png),
        Cow::Borrowed(_) => Err(data),
    })
    .await;
    match converted {
        Ok(Ok(png)) => {
            CACHE.put(key, Arc::from(png.as_slice()));
            png
        }
        Ok(Err(original)) => original,
        Err(_) => Vec::new(),
    }
}

static CACHE: Converted = Converted {
    inner: Mutex::new(None),
};

/// Converted pictures by key, the least lately used going first once they
/// take more than [`CACHE_BYTES`]. Kept in memory only: some were sent
/// encrypted.
struct Converted {
    inner: Mutex<Option<Entries>>,
}

#[derive(Default)]
struct Entries {
    map: HashMap<String, Arc<[u8]>>,
    order: VecDeque<String>,
    total: usize,
}

impl Converted {
    fn get(&self, key: &str) -> Option<Arc<[u8]>> {
        let mut guard = self.inner.lock().ok()?;
        let Entries { map, order, .. } = guard.as_mut()?;
        let found = map.get(key)?.clone();
        if let Some(at) = order.iter().position(|k| k == key) {
            let k = order.remove(at)?;
            order.push_back(k);
        }
        Some(found)
    }

    fn put(&self, key: String, data: Arc<[u8]>) {
        let Ok(mut guard) = self.inner.lock() else { return };
        let Entries { map, order, total } = guard.get_or_insert_with(Default::default);
        if data.len() > CACHE_BYTES {
            return;
        }
        if let Some(old) = map.insert(key.clone(), data.clone()) {
            *total -= old.len();
            order.retain(|k| *k != key);
        }
        *total += data.len();
        order.push_back(key);
        while *total > CACHE_BYTES {
            let Some(oldest) = order.pop_front() else { break };
            if let Some(gone) = map.remove(&oldest) {
                *total -= gone.len();
            }
        }
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    fn encoded(format: ImageFormat, picture: &DynamicImage) -> Vec<u8> {
        let mut out = Vec::new();
        picture.write_to(&mut Cursor::new(&mut out), format).unwrap();
        out
    }

    fn sample() -> DynamicImage {
        DynamicImage::ImageRgba8(image::RgbaImage::from_fn(40, 30, |x, y| {
            image::Rgba([(x * 6) as u8, (y * 8) as u8, 90, 200])
        }))
    }

    #[test]
    fn kinds_and_types_come_from_the_bytes() {
        let png = encoded(ImageFormat::Png, &sample());
        assert_eq!(Kind::of(&png), Some(Kind::Png));
        assert_eq!(
            mime_of(&encoded(ImageFormat::Tiff, &sample())).unwrap().essence_str(),
            "image/tiff"
        );
        assert_eq!(Kind::of(&encoded(ImageFormat::Qoi, &sample())), Some(Kind::Qoi));
        assert_eq!(Kind::of(b"just some text, not a picture"), None);
    }

    #[test]
    fn what_the_app_draws_is_left_alone() {
        let png = encoded(ImageFormat::Png, &sample());
        assert!(matches!(drawable(&png, None), Cow::Borrowed(_)));
        let text = b"not a picture at all".to_vec();
        assert!(matches!(drawable(&text, None), Cow::Borrowed(_)));
    }

    #[test]
    fn other_formats_become_png_no_bigger_than_asked() {
        for format in [ImageFormat::Tiff, ImageFormat::Tga, ImageFormat::Qoi] {
            let data = encoded(format, &sample());
            let shown = drawable(&data, None);
            assert_eq!(Kind::of(&shown), Some(Kind::Png), "{format:?}");
            let back = image::load_from_memory(&shown).unwrap();
            assert_eq!((back.width(), back.height()), (40, 30));
            assert!(back.color().has_alpha());
            let small = drawable(&data, Some(20));
            let back = image::load_from_memory(&small).unwrap();
            assert_eq!(back.width(), 20);
        }
    }

    // Made with `magick` (AVIF, 10-bit with alpha) and `cjxl`.
    const AVIF: &[u8] = include_bytes!("../tests/pictures/gradient.avif");
    const JXL: &[u8] = include_bytes!("../tests/pictures/gradient.jxl");

    #[test]
    fn avif_and_jpeg_xl_are_decoded() {
        assert_eq!(Kind::of(AVIF), Some(Kind::Avif));
        assert_eq!(Kind::of(JXL), Some(Kind::Jxl));
        for data in [AVIF, JXL] {
            let picture = decode(data).unwrap();
            assert_eq!((picture.width(), picture.height()), (320, 200));
            let png = drawable(data, Some(160));
            assert_eq!(Kind::of(&png), Some(Kind::Png));
            // Red at the top, blue at the bottom, as it was drawn.
            let back = image::load_from_memory(&png).unwrap().to_rgba8();
            let (top, bottom) = (back.get_pixel(80, 1), back.get_pixel(80, 98));
            assert!(top[0] > 200 && top[2] < 60 && bottom[2] > 200, "{top:?} {bottom:?}");
        }
    }

    #[test]
    fn edited_pictures_are_jpeg_unless_see_through() {
        let solid: Vec<u8> = (0..6 * 4).flat_map(|_| [200, 120, 40, 255]).collect();
        let (data, ext) = encode_edited(solid.clone(), 6, 4).unwrap();
        assert_eq!((Kind::of(&data), ext), (Some(Kind::Jpeg), "jpg"));
        let mut clear = solid.clone();
        clear[3] = 0;
        let (data, ext) = encode_edited(clear, 6, 4).unwrap();
        assert_eq!((Kind::of(&data), ext), (Some(Kind::Png), "png"));
        assert!(encode_edited(vec![0; 7], 6, 4).is_none());
    }

    #[test]
    fn emoji_get_a_webp_copy() {
        let copy = web_copy(&encoded(ImageFormat::Tiff, &sample())).unwrap();
        assert_eq!(Kind::of(&copy), Some(Kind::Webp));
        let back = image::load_from_memory(&copy).unwrap().to_rgba8();
        assert_eq!(back.get_pixel(3, 2), sample().to_rgba8().get_pixel(3, 2), "lossless");
        assert!(web_copy(b"not a picture").is_none());
    }

    #[tokio::test]
    async fn conversions_are_remembered() {
        let data = encoded(ImageFormat::Tiff, &sample());
        let first = drawable_cached("tiff".into(), data.clone(), None).await;
        assert_eq!(Kind::of(&first), Some(Kind::Png));
        assert!(CACHE.get("tiff").is_some());
        assert_eq!(drawable_cached("tiff".into(), data, None).await, first);
    }
}
