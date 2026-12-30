//! A WebM or Matroska video's first picture, for its poster: VP8 and VP9,
//! as screen recorders (GNOME's, KDE's Spectacle, browsers) save them,
//! decoded by the libvpx that WebRTC already links in for calls.

use std::ffi::{c_int, c_long, c_uint, c_void};

use image::RgbImage;

use crate::video_frames::{BRIGHT_ENOUGH, FURTHEST_SAMPLE, MOST_SAMPLES, brightness};
use crate::videos::{EBML, SEGMENT, TRACK_ENTRY, TRACK_TYPE, TRACKS, elements, uint, vint};

const TRACK_NUMBER: u64 = 0xD7;
const CODEC_ID: u64 = 0x86;
const CLUSTER: u64 = 0x1F43_B675;
const SIMPLE_BLOCK: u64 = 0xA3;
const BLOCK_GROUP: u64 = 0xA0;
const BLOCK: u64 = 0xA1;

#[derive(Clone, Copy, PartialEq, Debug)]
enum Codec {
    Vp8,
    Vp9,
}

/// A picture from early in the video: the first that isn't nearly black
/// among its first few seconds, or the last decoded.
pub fn first_frame(data: &[u8]) -> Option<RgbImage> {
    let (track, codec) = video_track(data)?;
    let mut decoder = Vpx::new(codec)?;
    let mut last = None;
    for (seen, frame) in frames(data, track).enumerate() {
        if seen >= MOST_SAMPLES {
            break;
        }
        let Some(picture) = decoder.decode(frame) else { continue };
        if brightness(&picture) >= BRIGHT_ENOUGH {
            return Some(picture);
        }
        last = Some(picture);
    }
    last
}

/// The first video track's number and codec, if it's one we decode.
fn video_track(data: &[u8]) -> Option<(u64, Codec)> {
    let (id, _) = elements(data).next()?;
    if id != EBML {
        return None;
    }
    let segment = elements(data).find(|(id, _)| *id == SEGMENT)?.1;
    let tracks = elements(segment).find(|(id, _)| *id == TRACKS)?.1;
    elements(tracks).filter(|(id, _)| *id == TRACK_ENTRY).find_map(|(_, entry)| {
        let field = |want| elements(entry).find(|(id, _)| *id == want).map(|(_, v)| v);
        if uint(field(TRACK_TYPE)?)? != 1 {
            return None;
        }
        let codec = match field(CODEC_ID)? {
            b"V_VP8" => Codec::Vp8,
            b"V_VP9" => Codec::Vp9,
            _ => return None,
        };
        Some((uint(field(TRACK_NUMBER)?)?, codec))
    })
}

/// The track's frames in order, from the clusters near the start.
fn frames(data: &[u8], track: u64) -> impl Iterator<Item = &[u8]> {
    let segment = elements(data).find(|(id, _)| *id == SEGMENT).map(|(_, s)| s).unwrap_or_default();
    let mut found = Vec::new();
    clusters(segment, track, &mut found);
    found.into_iter()
}

/// Gathers the track's frames from `data`'s clusters. A live recording's
/// cluster has no size and so runs to the end, holding the ones after it.
fn clusters<'a>(data: &'a [u8], track: u64, found: &mut Vec<&'a [u8]>) {
    for (id, body) in elements(data) {
        if found.len() >= FURTHEST_SAMPLE {
            return;
        }
        match id {
            CLUSTER => clusters(body, track, found),
            SIMPLE_BLOCK => found.extend(block(body, track)),
            BLOCK_GROUP => {
                found.extend(elements(body).find(|(id, _)| *id == BLOCK).and_then(|(_, b)| block(b, track)));
            }
            _ => {}
        }
    }
}

/// A block's frame, when it's the track's and not laced (video never is).
fn block(body: &[u8], track: u64) -> Option<&[u8]> {
    let (number, len) = vint(body, false)?;
    let flags = *body.get(len + 2)?;
    (number == track && flags & 0x06 == 0).then(|| body.get(len + 3..)).flatten()
}

// libvpx, as WebRTC's library has it on every platform.
#[repr(C)]
struct VpxImage {
    fmt: c_int,
    cs: c_int,
    range: c_int,
    w: c_uint,
    h: c_uint,
    bit_depth: c_uint,
    d_w: c_uint,
    d_h: c_uint,
    r_w: c_uint,
    r_h: c_uint,
    x_chroma_shift: c_uint,
    y_chroma_shift: c_uint,
    planes: [*const u8; 4],
    stride: [c_int; 4],
}

/// `vpx_codec_ctx_t`, which is 56 bytes; room to spare, zeroed.
#[repr(C, align(8))]
struct VpxContext([u8; 128]);

unsafe extern "C" {
    fn vpx_codec_vp8_dx() -> *const c_void;
    fn vpx_codec_vp9_dx() -> *const c_void;
    fn vpx_codec_dec_init_ver(
        ctx: *mut VpxContext,
        iface: *const c_void,
        cfg: *const c_void,
        flags: c_long,
        ver: c_int,
    ) -> c_int;
    fn vpx_codec_decode(
        ctx: *mut VpxContext,
        data: *const u8,
        size: c_uint,
        user_priv: *mut c_void,
        deadline: c_long,
    ) -> c_int;
    fn vpx_codec_get_frame(ctx: *mut VpxContext, iter: *mut *const c_void) -> *const VpxImage;
    fn vpx_codec_destroy(ctx: *mut VpxContext) -> c_int;
}

/// `VPX_DECODER_ABI_VERSION`: 3 + (4 + `VPX_IMAGE_ABI_VERSION`, 5). libvpx
/// turns down any other, so a changed layout fails safely.
const VPX_DECODER_ABI_VERSION: c_int = 12;

const FMT_PLANAR: c_int = 0x100;
const FMT_HIGHBITDEPTH: c_int = 0x800;

struct Vpx(Box<VpxContext>);

impl Vpx {
    fn new(codec: Codec) -> Option<Self> {
        let mut ctx = Box::new(VpxContext([0; 128]));
        // SAFETY: the interfaces are libvpx's statics; ctx is zeroed and
        // larger than the context, and is destroyed only once set up.
        let ok = unsafe {
            let iface = match codec {
                Codec::Vp8 => vpx_codec_vp8_dx(),
                Codec::Vp9 => vpx_codec_vp9_dx(),
            };
            vpx_codec_dec_init_ver(&mut *ctx, iface, std::ptr::null(), 0, VPX_DECODER_ABI_VERSION) == 0
        };
        ok.then(|| Self(ctx))
    }

    /// The frame `data` finishes, in colour.
    fn decode(&mut self, data: &[u8]) -> Option<RgbImage> {
        let size = c_uint::try_from(data.len()).ok()?;
        // SAFETY: data outlives the call; the image libvpx hands back stays
        // its own until the next decode, and is read before then.
        unsafe {
            if vpx_codec_decode(&mut *self.0, data.as_ptr(), size, std::ptr::null_mut(), 0) != 0 {
                return None;
            }
            let mut iter = std::ptr::null();
            let mut picture = None;
            loop {
                let image = vpx_codec_get_frame(&mut *self.0, &mut iter);
                if image.is_null() {
                    break;
                }
                picture = rgb(&*image);
            }
            picture
        }
    }
}

impl Drop for Vpx {
    fn drop(&mut self) {
        // SAFETY: set up in new, and destroyed only here.
        unsafe {
            vpx_codec_destroy(&mut *self.0);
        }
    }
}

/// An 8-bit planar YUV image as RGB (BT.601, limited range, as WebM's
/// VP8 and VP9 are unless they say otherwise).
///
/// # Safety
/// `image` is one libvpx just decoded: its planes hold `d_h` rows of
/// `stride` bytes, subsampled by the chroma shifts.
unsafe fn rgb(image: &VpxImage) -> Option<RgbImage> {
    if image.fmt & FMT_PLANAR == 0
        || image.fmt & FMT_HIGHBITDEPTH != 0
        || image.x_chroma_shift > 1
        || image.y_chroma_shift > 1
    {
        return None;
    }
    let (width, height) = (image.d_w, image.d_h);
    if width == 0 || height == 0 || image.planes[..3].iter().any(|p| p.is_null()) {
        return None;
    }
    let (xs, ys) = (image.x_chroma_shift, image.y_chroma_shift);
    let row = |plane: usize, y: u32| {
        let shift = if plane == 0 { 0 } else { ys };
        let len = if plane == 0 { width } else { (width + xs) >> xs };
        // SAFETY: as the function's contract says.
        unsafe {
            std::slice::from_raw_parts(
                image.planes[plane].offset((y >> shift) as isize * image.stride[plane] as isize),
                len as usize,
            )
        }
    };
    let mut out = RgbImage::new(width, height);
    for y in 0..height {
        let (luma, u, v) = (row(0, y), row(1, y), row(2, y));
        for x in 0..width {
            let c = (i32::from(luma[x as usize]) - 16) * 298;
            let d = i32::from(u[(x >> xs) as usize]) - 128;
            let e = i32::from(v[(x >> xs) as usize]) - 128;
            let clamp = |n: i32| ((n + 128) >> 8).clamp(0, 255) as u8;
            out.put_pixel(x, y, image::Rgb([clamp(c + 409 * e), clamp(c - 100 * d - 208 * e), clamp(c + 516 * d)]));
        }
    }
    Some(out)
}

#[cfg(test)]
mod tests {
    use super::*;

    fn near(got: &image::Rgb<u8>, want: [u8; 3]) -> bool {
        got.0.iter().zip(want).all(|(g, w)| g.abs_diff(w) < 24)
    }

    #[test]
    fn vp8_and_vp9_give_their_first_frame_that_isnt_black() {
        // A second of black, then red, a keyframe every 10.
        for clip in [
            &include_bytes!("../tests/videos/fades-in-vp8.webm")[..],
            &include_bytes!("../tests/videos/fades-in-vp9.webm")[..],
            // As a live recording (Spectacle's, a browser's) is, its
            // segment and clusters unsized.
            &include_bytes!("../tests/videos/live-vp9.webm")[..],
        ] {
            let picture = first_frame(clip).expect("a picture");
            assert_eq!(picture.dimensions(), (160, 90));
            assert!(near(picture.get_pixel(80, 45), [0xD0, 0x20, 0x20]), "{:?}", picture.get_pixel(80, 45));
        }
    }

    #[test]
    fn the_track_and_codec_come_from_its_headers() {
        assert_eq!(video_track(include_bytes!("../tests/videos/fades-in-vp8.webm")), Some((1, Codec::Vp8)));
        assert_eq!(video_track(include_bytes!("../tests/videos/fades-in-vp9.webm")), Some((1, Codec::Vp9)));
        assert_eq!(video_track(include_bytes!("../tests/videos/fades-in.mp4")), None);
        assert!(first_frame(b"not a video at all").is_none());
    }
}
