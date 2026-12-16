//! What's behind us on camera: blurred, or a picture in its place, as
//! Discord's video backgrounds. Done here, on the device: MediaPipe's
//! selfie segmentation (Apache 2.0, in `models/`) tells us from what's
//! behind, run with tract, so nothing leaves the device and every system
//! gets it alike. The frame's own pixels are kept where we are; elsewhere
//! the blur or the picture is mixed in, softened at the edge.

use std::sync::{Arc, LazyLock};

use livekit::webrtc::prelude::{I420Buffer, VideoBuffer, VideoRotation};
use tract_onnx::prelude::*;

use crate::camera::CameraFrame;

/// What's put behind us.
#[derive(Clone)]
pub enum Backdrop {
    /// What's there, blurred.
    Blur,
    /// A picture, cropped to fill the frame; one of [BUILT_IN] or our own.
    Picture(Arc<image::RgbImage>),
}

impl std::fmt::Debug for Backdrop {
    fn fmt(&self, f: &mut std::fmt::Formatter<'_>) -> std::fmt::Result {
        match self {
            Self::Blur => f.write_str("Blur"),
            Self::Picture(p) => write!(f, "Picture({}×{})", p.width(), p.height()),
        }
    }
}

/// The pictures that come with Miscord, by name: soft gradients, drawn
/// rather than shipped, so there's nothing anyone else made to license.
pub const BUILT_IN: [&str; 4] = ["dusk", "ocean", "forest", "studio"];

/// A built-in picture by its name in [BUILT_IN].
pub fn built_in(name: &str) -> Option<image::RgbImage> {
    let (top, bottom, glow): ([f32; 3], [f32; 3], [f32; 3]) = match name {
        "dusk" => ([0.18, 0.11, 0.33], [0.93, 0.48, 0.36], [1.0, 0.78, 0.55]),
        "ocean" => ([0.02, 0.16, 0.30], [0.10, 0.55, 0.62], [0.55, 0.90, 0.92]),
        "forest" => ([0.06, 0.20, 0.13], [0.33, 0.52, 0.27], [0.85, 0.92, 0.62]),
        "studio" => ([0.16, 0.16, 0.18], [0.36, 0.36, 0.39], [0.62, 0.62, 0.66]),
        _ => return None,
    };
    let (w, h) = (1280u32, 720u32);
    Some(image::RgbImage::from_fn(w, h, |x, y| {
        let (fx, fy) = (x as f32 / w as f32, y as f32 / h as f32);
        // A gradient top to bottom, with a soft light behind where a head is.
        let d = ((fx - 0.5) * 1.6).hypot(fy - 0.38);
        let light = (1.0 - d / 0.75).clamp(0.0, 1.0).powf(2.0) * 0.45;
        let mut px = [0u8; 3];
        for c in 0..3 {
            let base = top[c] + (bottom[c] - top[c]) * fy;
            px[c] = ((base + (glow[c] - base) * light).clamp(0.0, 1.0) * 255.0) as u8;
        }
        image::Rgb(px)
    }))
}

/// A built-in picture, small, as a PNG, for picking one.
pub fn built_in_preview(name: &str) -> Option<Vec<u8>> {
    let small = image::imageops::thumbnail(&built_in(name)?, 160, 90);
    let mut png = Vec::new();
    small
        .write_to(&mut std::io::Cursor::new(&mut png), image::ImageFormat::Png)
        .ok()?;
    Some(png)
}

/// A picture of our own, from its file: any format the image crate reads.
pub fn picture(path: &std::path::Path) -> crate::session::Result<image::RgbImage> {
    let picture =
        image::open(path).map_err(|e| crate::session::Error::Media(format!("can't read that picture: {e}")))?;
    // Never bigger than a frame needs.
    Ok(picture.thumbnail(1920, 1920).to_rgb8())
}

/// One of the two models: landscape for a webcam's 16:9, square for a
/// phone held upright.
struct Model {
    plan: Arc<TypedRunnableModel>,
    width: usize,
    height: usize,
}

fn load(bytes: &[u8], width: usize, height: usize) -> Option<Model> {
    let loaded = (|| -> TractResult<Arc<TypedRunnableModel>> {
        let model = tract_onnx::onnx().model_for_read(&mut std::io::Cursor::new(bytes))?;
        let batch = model.symbols.sym("batch_size");
        model
            .into_typed()?
            .set_symbols(&std::iter::once((batch, TDim::from(1))).collect())?
            .into_optimized()?
            .into_runnable()
    })();
    match loaded {
        Ok(plan) => Some(Model { plan, width, height }),
        Err(e) => {
            tracing::warn!("no person segmentation for the camera's background: {e}");
            None
        }
    }
}

static LANDSCAPE: LazyLock<Option<Model>> =
    LazyLock::new(|| load(include_bytes!("../models/selfie_segmentation_landscape.onnx"), 256, 144));
static SQUARE: LazyLock<Option<Model>> =
    LazyLock::new(|| load(include_bytes!("../models/selfie_segmentation.onnx"), 256, 256));

fn degrees(rotation: VideoRotation) -> u32 {
    match rotation {
        VideoRotation::VideoRotation0 => 0,
        VideoRotation::VideoRotation90 => 90,
        VideoRotation::VideoRotation180 => 180,
        VideoRotation::VideoRotation270 => 270,
    }
}

/// Where a point of the upright picture is in a buffer that's turned
/// `rotation` clockwise to be upright, both as fractions of their sides.
fn to_buffer(ux: f32, uy: f32, rotation: u32) -> (f32, f32) {
    match rotation {
        90 => (uy, 1.0 - ux),
        180 => (1.0 - ux, 1.0 - uy),
        270 => (1.0 - uy, ux),
        _ => (ux, uy),
    }
}

/// [to_buffer]'s other way.
fn to_upright(bx: f32, by: f32, rotation: u32) -> (f32, f32) {
    match rotation {
        90 => (1.0 - by, bx),
        180 => (1.0 - bx, 1.0 - by),
        270 => (by, 1.0 - bx),
        _ => (bx, by),
    }
}

/// A frame's three planes, as they're read.
struct Planes<'a> {
    y: &'a [u8],
    u: &'a [u8],
    v: &'a [u8],
    strides: (usize, usize, usize),
    width: usize,
    height: usize,
}

impl Planes<'_> {
    /// The pixel at `(bx, by)`, fractions of the sides, as RGB 0 to 1.
    fn rgb(&self, bx: f32, by: f32) -> [f32; 3] {
        let x = ((bx * self.width as f32) as usize).min(self.width - 1);
        let y = ((by * self.height as f32) as usize).min(self.height - 1);
        let luma = self.y[y * self.strides.0 + x] as f32 - 16.0;
        let u = self.u[(y / 2) * self.strides.1 + x / 2] as f32 - 128.0;
        let v = self.v[(y / 2) * self.strides.2 + x / 2] as f32 - 128.0;
        let l = 1.164 * luma;
        [
            ((l + 1.596 * v) / 255.0).clamp(0.0, 1.0),
            ((l - 0.392 * u - 0.813 * v) / 255.0).clamp(0.0, 1.0),
            ((l + 2.017 * u) / 255.0).clamp(0.0, 1.0),
        ]
    }
}

/// Puts a [Backdrop] behind us in each camera frame, keeping what it needs
/// from one to the next: the last mask, to steady the edge, and the
/// picture made to the frame's size.
pub struct Backdropper {
    backdrop: Backdrop,
    /// The last mask, the model's size, and which model.
    last: Option<(Vec<f32>, usize, usize)>,
    /// The picture as a frame, for a size and rotation.
    picture: Option<((u32, u32, u32), I420Buffer)>,
    /// The model's slow here (a phone): it runs every other frame, the
    /// last mask kept between.
    slow: bool,
    odd: bool,
}

/// Longer than this a frame, the model runs every other frame.
const SLOW: std::time::Duration = std::time::Duration::from_millis(20);

impl Backdropper {
    pub fn new(backdrop: Backdrop) -> Self {
        Self {
            backdrop,
            last: None,
            picture: None,
            slow: false,
            odd: false,
        }
    }

    /// `frame` with the backdrop behind us; as it was, unchanged, when
    /// there's no model to tell us apart.
    pub fn apply(&mut self, frame: &CameraFrame) -> Option<CameraFrame> {
        let rotation = degrees(frame.rotation);
        let buffer = &frame.buffer;
        let (width, height) = (buffer.width(), buffer.height());
        if width < 2 || height < 2 {
            return None;
        }
        let (sy, su, sv) = buffer.strides();
        let (y, u, v) = buffer.data();
        let planes = Planes {
            y,
            u,
            v,
            strides: (sy as usize, su as usize, sv as usize),
            width: width as usize,
            height: height as usize,
        };
        let upright_wide = if rotation.is_multiple_of(180) {
            width >= height
        } else {
            height >= width
        };
        let model = if upright_wide {
            LANDSCAPE.as_ref()
        } else {
            SQUARE.as_ref()
        }?;
        self.odd = !self.odd;
        let mask = match &self.last {
            Some((last, w, h)) if self.slow && self.odd && (*w, *h) == (model.width, model.height) => last.clone(),
            _ => {
                let started = std::time::Instant::now();
                let mask = self.mask(model, &planes, rotation)?;
                self.slow = started.elapsed() > SLOW;
                mask
            }
        };
        let alpha = alpha(
            &mask,
            model.width,
            model.height,
            width as usize,
            height as usize,
            rotation,
        );

        // What goes behind: the frame blurred, or the picture.
        let mut out = copy(buffer);
        let behind = match &self.backdrop {
            Backdrop::Blur => {
                let (bw, bh) = (((width / 16) as i32).max(2), ((height / 16) as i32).max(2));
                let mut small = out.scale(bw, bh);
                small.scale(width as i32, height as i32)
            }
            Backdrop::Picture(picture) => {
                let key = (width, height, rotation);
                if self.picture.as_ref().is_none_or(|(k, _)| *k != key) {
                    self.picture = Some((key, picture_frame(picture, width, height, rotation)));
                }
                copy(&self.picture.as_ref().unwrap().1)
            }
        };
        mix(&mut out, &behind, &alpha);
        Some(CameraFrame::new(frame.rotation, out))
    }

    /// The model's mask of us in `planes`, upright, steadied by the last.
    fn mask(&mut self, model: &Model, planes: &Planes, rotation: u32) -> Option<Vec<f32>> {
        let (mw, mh) = (model.width, model.height);
        let input: Tensor = tract_ndarray::Array4::from_shape_fn((1, 3, mh, mw), |(_, c, my, mx)| {
            let (ux, uy) = ((mx as f32 + 0.5) / mw as f32, (my as f32 + 0.5) / mh as f32);
            let (bx, by) = to_buffer(ux, uy, rotation);
            planes.rgb(bx, by)[c]
        })
        .into();
        let output = match model.plan.run(tvec!(input.into())) {
            Ok(output) => output,
            Err(e) => {
                tracing::debug!("person segmentation failed: {e}");
                return None;
            }
        };
        let raw = output[0].to_plain_array_view::<f32>().ok()?;
        let mut mask: Vec<f32> = raw.iter().copied().collect();
        if mask.len() != mw * mh {
            return None;
        }
        // Less flicker at the edge: part of the last frame's mask.
        if let Some((last, w, h)) = &self.last
            && (*w, *h) == (mw, mh)
        {
            for (now, before) in mask.iter_mut().zip(last) {
                *now = *now * 0.6 + before * 0.4;
            }
        }
        self.last = Some((mask.clone(), mw, mh));
        Some(mask)
    }
}

/// How much of the frame to keep at each chroma pixel (two by two of the
/// frame's), 0 to 255, from the upright `mask`.
fn alpha(mask: &[f32], mw: usize, mh: usize, width: usize, height: usize, rotation: u32) -> Vec<u8> {
    let (cw, ch) = (width.div_ceil(2), height.div_ceil(2));
    let sample = |ux: f32, uy: f32| -> f32 {
        // Bilinear, between the mask's pixel centres.
        let (fx, fy) = (
            (ux * mw as f32 - 0.5).clamp(0.0, (mw - 1) as f32),
            (uy * mh as f32 - 0.5).clamp(0.0, (mh - 1) as f32),
        );
        let (x0, y0) = (fx as usize, fy as usize);
        let (x1, y1) = ((x0 + 1).min(mw - 1), (y0 + 1).min(mh - 1));
        let (tx, ty) = (fx - x0 as f32, fy - y0 as f32);
        let top = mask[y0 * mw + x0] * (1.0 - tx) + mask[y0 * mw + x1] * tx;
        let bottom = mask[y1 * mw + x0] * (1.0 - tx) + mask[y1 * mw + x1] * tx;
        top * (1.0 - ty) + bottom * ty
    };
    let mut alpha = vec![0u8; cw * ch];
    for cy in 0..ch {
        for cx in 0..cw {
            let (bx, by) = ((cx as f32 + 0.5) / cw as f32, (cy as f32 + 0.5) / ch as f32);
            let (ux, uy) = to_upright(bx, by, rotation);
            // A firmer edge than the model's own, still soft.
            let a = ((sample(ux, uy) - 0.3) / 0.4).clamp(0.0, 1.0);
            alpha[cy * cw + cx] = (a * a * (3.0 - 2.0 * a) * 255.0) as u8;
        }
    }
    alpha
}

/// A copy of `buffer`.
fn copy(buffer: &I420Buffer) -> I420Buffer {
    let (width, height) = (buffer.width(), buffer.height());
    let mut out = I420Buffer::new(width, height);
    let (sy, su, sv) = buffer.strides();
    let (dy, du, dv) = out.strides();
    let (y, u, v) = buffer.data();
    let (oy, ou, ov) = out.data_mut();
    let rows = |src: &[u8], s: u32, dst: &mut [u8], d: u32, w: u32, h: u32| {
        for row in 0..h as usize {
            let (s, d, w) = (s as usize, d as usize, w as usize);
            dst[row * d..row * d + w].copy_from_slice(&src[row * s..row * s + w]);
        }
    };
    let (cw, ch) = (buffer.chroma_width(), buffer.chroma_height());
    rows(y, sy, oy, dy, width, height);
    rows(u, su, ou, du, cw, ch);
    rows(v, sv, ov, dv, cw, ch);
    out
}

/// `out` kept where `alpha` says, `behind` elsewhere.
fn mix(out: &mut I420Buffer, behind: &I420Buffer, alpha: &[u8]) {
    let (width, height) = (out.width() as usize, out.height() as usize);
    let cw = width.div_ceil(2);
    let (cwu, chu) = (out.chroma_width() as usize, out.chroma_height() as usize);
    let (dy, du, dv) = out.strides();
    let (by, bu, bv) = behind.strides();
    let (y, u, v) = behind.data();
    let (oy, ou, ov) = out.data_mut();
    let blend = |front: u8, back: u8, a: u8| -> u8 {
        ((front as u32 * a as u32 + back as u32 * (255 - a as u32) + 127) / 255) as u8
    };
    for row in 0..height {
        for x in 0..width {
            let a = alpha[(row / 2) * cw + x / 2];
            let o = row * dy as usize + x;
            oy[o] = blend(oy[o], y[row * by as usize + x], a);
        }
    }
    for row in 0..chu {
        for x in 0..cwu {
            let a = alpha[row * cw + x];
            let o = row * du as usize + x;
            ou[o] = blend(ou[o], u[row * bu as usize + x], a);
            let o = row * dv as usize + x;
            ov[o] = blend(ov[o], v[row * bv as usize + x], a);
        }
    }
}

/// `picture` cropped to fill a `width`×`height` buffer that's turned
/// `rotation` clockwise to be upright, so it's upright when we are.
fn picture_frame(picture: &image::RgbImage, width: u32, height: u32, rotation: u32) -> I420Buffer {
    let (uw, uh) = if rotation.is_multiple_of(180) {
        (width, height)
    } else {
        (height, width)
    };
    // Cover: scaled to fill the upright frame, the middle kept.
    let (pw, ph) = (picture.width() as f32, picture.height() as f32);
    let scale = f32::max(uw as f32 / pw, uh as f32 / ph);
    let (sw, sh) = ((pw * scale).ceil() as u32, (ph * scale).ceil() as u32);
    let scaled = image::imageops::resize(picture, sw.max(uw), sh.max(uh), image::imageops::FilterType::Triangle);
    let (ox, oy) = ((scaled.width() - uw) / 2, (scaled.height() - uh) / 2);
    let mut rgba = vec![0u8; (width * height * 4) as usize];
    for by in 0..height {
        for bx in 0..width {
            let (ux, uy) = to_upright(
                (bx as f32 + 0.5) / width as f32,
                (by as f32 + 0.5) / height as f32,
                rotation,
            );
            let px = ((ux * uw as f32) as u32).min(uw - 1) + ox;
            let py = ((uy * uh as f32) as u32).min(uh - 1) + oy;
            let p = scaled.get_pixel(px, py).0;
            let i = ((by * width + bx) * 4) as usize;
            rgba[i..i + 4].copy_from_slice(&[p[0], p[1], p[2], 255]);
        }
    }
    let mut buffer = I420Buffer::new(width, height);
    let (sy, su, sv) = buffer.strides();
    let (y, u, v) = buffer.data_mut();
    // libyuv's ABGR is R, G, B, A in memory.
    livekit::webrtc::native::yuv_helper::abgr_to_i420(
        &rgba,
        width * 4,
        y,
        sy,
        u,
        su,
        v,
        sv,
        width as i32,
        height as i32,
    );
    buffer
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn turning_to_upright_and_back_lands_where_it_started() {
        for rotation in [0, 90, 180, 270] {
            let (bx, by) = to_buffer(0.2, 0.7, rotation);
            let (ux, uy) = to_upright(bx, by, rotation);
            assert!((ux - 0.2).abs() < 1e-6 && (uy - 0.7).abs() < 1e-6, "{rotation}");
        }
        // A phone's camera, turned 90° clockwise to be upright: the top of
        // what we see is the buffer's left side.
        assert_eq!(to_buffer(0.5, 0.0, 90), (0.0, 0.5));
    }

    #[test]
    fn the_mask_keeps_us_and_replaces_the_rest() {
        // A mask that's us on the left half, upright and unturned.
        let (mw, mh) = (8, 4);
        let mask: Vec<f32> = (0..mw * mh).map(|i| if i % mw < mw / 2 { 1.0 } else { 0.0 }).collect();
        let alpha = alpha(&mask, mw, mh, 16, 8, 0);
        assert_eq!(alpha[0], 255, "far left: us");
        assert_eq!(alpha[7], 0, "far right: behind");

        let mut front = I420Buffer::new(16, 8);
        let mut back = I420Buffer::new(16, 8);
        front.data_mut().0.fill(200);
        back.data_mut().0.fill(50);
        mix(&mut front, &back, &alpha);
        let (y, _, _) = front.data();
        assert_eq!(y[0], 200);
        assert_eq!(y[15], 50);
    }

    #[test]
    fn the_built_in_pictures_are_drawn() {
        for name in BUILT_IN {
            let picture = built_in(name).unwrap();
            assert_eq!((picture.width(), picture.height()), (1280, 720));
        }
        assert!(built_in("nope").is_none());
    }

    #[test]
    fn a_picture_fills_a_turned_frame_upright() {
        // Top half red, bottom half blue, upright.
        let picture = image::RgbImage::from_fn(100, 100, |_, y| {
            image::Rgb(if y < 50 { [255, 0, 0] } else { [0, 0, 255] })
        });
        // A phone's frame: 8 wide, 4 high as it's stored, turned 90° to be upright.
        let frame = picture_frame(&picture, 8, 4, 90);
        let (_, _, v) = frame.data();
        let (_, _, sv) = frame.strides();
        // Upright top is the buffer's left (see above): red, high V; the right is blue, low V.
        assert!(v[0] > 200, "left: red");
        assert!(v[(sv as usize) + 3] < 128, "right: blue");
    }

    #[test]
    fn both_models_load() {
        assert!(LANDSCAPE.is_some());
        assert!(SQUARE.is_some());
    }
}
