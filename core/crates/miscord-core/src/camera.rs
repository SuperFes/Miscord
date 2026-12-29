//! Our camera: frames from the platform's camera, shown to us and sent in
//! the call. On Linux they're read here, from V4L2; on Android Camera2
//! hands them in, through the bridge.

use std::sync::atomic::{AtomicU64, Ordering};
use std::sync::{Arc, Mutex};

use livekit::webrtc::prelude::{I420Buffer, VideoFrame, VideoRotation};
use livekit::webrtc::prelude::{VideoBuffer, VideoFormatType};
use livekit::webrtc::video_frame::native::VideoFrameBufferExt;

use crate::call_video::Frame;
use crate::calls::Call;
use crate::session::{Error, Result};

/// A frame of ours, as WebRTC sends it.
pub type CameraFrame = VideoFrame<I420Buffer>;

type Watcher = Box<dyn FnMut(&CameraFrame) + Send>;

#[derive(Default)]
struct Shared {
    watchers: Mutex<Vec<(u64, Watcher)>>,
    /// Those that want the camera's own picture, without the backdrop.
    raw: Mutex<Vec<(u64, Watcher)>>,
    next: AtomicU64,
    /// The latest frame's size.
    size: Mutex<Option<(u32, u32)>>,
    /// What's put behind us, on the camera's feed.
    backdrop: Mutex<Option<crate::camera_backdrop::Backdropper>>,
}

/// Where the camera's frames go: everything watching it, such as our own
/// view of it and the call it's sent in.
#[derive(Clone, Default)]
pub struct Feed(Arc<Shared>);

/// Watching a [Feed]: frames go to the callback until this is dropped.
pub struct FeedWatch {
    feed: Feed,
    id: u64,
}

impl Drop for FeedWatch {
    fn drop(&mut self) {
        self.feed.0.watchers.lock().unwrap().retain(|(id, _)| *id != self.id);
        self.feed.0.raw.lock().unwrap().retain(|(id, _)| *id != self.id);
    }
}

impl Feed {
    /// A new frame from the camera.
    pub fn push(&self, frame: CameraFrame) {
        self.push_ref(&frame);
    }

    /// A frame, kept to be pushed again, as a still screen's is so that
    /// those who start watching get a picture.
    pub fn push_ref(&self, frame: &CameraFrame) {
        *self.0.size.lock().unwrap() = Some((frame.buffer.width(), frame.buffer.height()));
        for (_, watcher) in self.0.raw.lock().unwrap().iter_mut() {
            watcher(frame);
        }
        let changed = self.0.backdrop.lock().unwrap().as_mut().and_then(|b| b.apply(frame));
        let frame = changed.as_ref().unwrap_or(frame);
        for (_, watcher) in self.0.watchers.lock().unwrap().iter_mut() {
            watcher(frame);
        }
    }

    /// Puts `backdrop` behind us in every frame from now on, for us and
    /// the call alike; none shows what's there.
    pub fn set_backdrop(&self, backdrop: Option<crate::camera_backdrop::Backdrop>) {
        *self.0.backdrop.lock().unwrap() = backdrop.map(crate::camera_backdrop::Backdropper::new);
    }

    /// Hands every frame to `on_frame` until the [FeedWatch] is dropped.
    pub fn watch(&self, on_frame: impl FnMut(&CameraFrame) + Send + 'static) -> FeedWatch {
        let id = self.0.next.fetch_add(1, Ordering::Relaxed);
        self.0.watchers.lock().unwrap().push((id, Box::new(on_frame)));
        FeedWatch { feed: self.clone(), id }
    }

    /// As [Feed::watch], but with what the camera sees, nothing put behind
    /// it: a QR code held up isn't blurred away as background.
    pub fn watch_raw(&self, on_frame: impl FnMut(&CameraFrame) + Send + 'static) -> FeedWatch {
        let id = self.0.next.fetch_add(1, Ordering::Relaxed);
        self.0.raw.lock().unwrap().push((id, Box::new(on_frame)));
        FeedWatch { feed: self.clone(), id }
    }
}

impl Call {
    /// Sends `feed` in the call as our camera, as Discord's camera button
    /// does; a camera already sent is replaced.
    pub async fn send_camera(&self, feed: &Feed) -> Result<()> {
        self.stop_camera().await;
        let sent = publish(self, feed, Kind::Camera).await?;
        *self.camera.lock().unwrap() = Some(sent);
        Ok(())
    }

    /// Takes our camera out of the call.
    pub async fn stop_camera(&self) {
        let sent = self.camera.lock().unwrap().take();
        unpublish(self, sent).await;
    }

    /// Whether our camera is in the call.
    pub fn sending_camera(&self) -> bool {
        self.camera.lock().unwrap().is_some()
    }
}

/// What a [Feed] is sent as.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub(crate) enum Kind {
    Camera,
    Screen,
}

/// Publishes `feed` in `call`'s room as a video track.
pub(crate) async fn publish(
    call: &Call,
    feed: &Feed,
    kind: Kind,
) -> Result<(livekit::prelude::LocalVideoTrack, FeedWatch)> {
    use livekit::options::{TrackPublishOptions, VideoEncoding};
    use livekit::prelude::{LocalTrack, LocalVideoTrack, TrackSource};
    use livekit::webrtc::video_source::native::NativeVideoSource;
    use livekit::webrtc::video_source::{RtcVideoSource, VideoResolution};

    let (width, height) = feed.0.size.lock().unwrap().unwrap_or((1280, 720));
    let source = NativeVideoSource::new(VideoResolution { width, height }, kind == Kind::Screen);
    let (name, options) = match kind {
        // Data saver: a lighter camera, from the next time it's turned on.
        Kind::Camera if crate::data_saver::on() => (
            "camera",
            TrackPublishOptions {
                source: TrackSource::Camera,
                video_encoding: Some(VideoEncoding {
                    max_bitrate: crate::data_saver::CAMERA_BPS,
                    max_framerate: crate::data_saver::CAMERA_FPS,
                }),
                ..Default::default()
            },
        ),
        Kind::Camera => ("camera", TrackPublishOptions { source: TrackSource::Camera, ..Default::default() }),
        // As picked, up to what the channel and its server allow.
        Kind::Screen => {
            let go_live = crate::screen::go_live();
            (
                "screen",
                {
                    let encoder = crate::screen::encoder();
                    tracing::info!("sharing a screen as {encoder:?}");
                    TrackPublishOptions {
                        source: TrackSource::Screenshare,
                        video_encoding: Some(VideoEncoding {
                            max_bitrate: crate::call_quality::for_call(call.room())
                                .await
                                .stream_bps(go_live.kbps()),
                            max_framerate: f64::from(go_live.fps),
                        }),
                        video_codec: encoder.codec,
                        scalability_mode: encoder.scalability.map(str::to_owned),
                        ..Default::default()
                    }
                },
            )
        }
    };
    let track = LocalVideoTrack::create_video_track(name, RtcVideoSource::Native(source.clone()));
    // Before publishing, so the first frames aren't missed.
    let watch = feed.watch(move |frame| {
        source.capture_frame(frame);
    });
    call.livekit()
        .local_participant()
        .publish_track(LocalTrack::Video(track.clone()), options)
        .await
        .map_err(|e| Error::Media(format!("can't send the {name}: {e}")))?;
    Ok((track, watch))
}

/// Takes what [publish] sent out of `call`'s room.
pub(crate) async fn unpublish(call: &Call, sent: Option<(livekit::prelude::LocalVideoTrack, FeedWatch)>) {
    let Some((track, watch)) = sent else { return };
    drop(watch);
    if let Err(e) = call.livekit().local_participant().unpublish_track(&track.sid()).await {
        tracing::debug!("couldn't take {} out of the call: {e}", track.name());
    }
}

/// Our camera or screen in a call, while it's sent.
pub(crate) type Sent = Mutex<Option<(livekit::prelude::LocalVideoTrack, FeedWatch)>>;

/// `frame` as RGBA, to show.
pub fn to_rgba(frame: &CameraFrame) -> Frame {
    let buffer = &frame.buffer;
    let (width, height) = (buffer.width(), buffer.height());
    let mut rgba = vec![0u8; (width * height * 4) as usize];
    // libyuv's ABGR is R, G, B, A in memory; see call_video::to_rgba.
    buffer.to_argb(VideoFormatType::ABGR, &mut rgba, width * 4, width as i32, height as i32);
    let rotation = match frame.rotation {
        VideoRotation::VideoRotation0 => 0,
        VideoRotation::VideoRotation90 => 90,
        VideoRotation::VideoRotation180 => 180,
        VideoRotation::VideoRotation270 => 270,
    };
    Frame { width, height, rotation, rgba }
}

/// A frame of `buffer`, to be turned `degrees` clockwise to be upright.
pub fn frame(buffer: I420Buffer, degrees: u32) -> CameraFrame {
    let rotation = match degrees % 360 {
        90 => VideoRotation::VideoRotation90,
        180 => VideoRotation::VideoRotation180,
        270 => VideoRotation::VideoRotation270,
        _ => VideoRotation::VideoRotation0,
    };
    VideoFrame::new(rotation, buffer)
}

/// A picture in three planes, each sampled every `pixel_stride` bytes, as
/// Android's YUV_420_888 is: chroma is planar (1) or interleaved (2).
pub struct Planes<'a> {
    pub width: u32,
    pub height: u32,
    pub y: &'a [u8],
    pub y_stride: usize,
    pub u: &'a [u8],
    pub v: &'a [u8],
    pub uv_stride: usize,
    pub uv_pixel_stride: usize,
}

impl Planes<'_> {
    pub fn to_i420(&self) -> I420Buffer {
        let mut buffer = I420Buffer::new(self.width, self.height);
        let (sy, su, sv) = buffer.strides();
        let (cw, ch) = (buffer.chroma_width() as usize, buffer.chroma_height() as usize);
        let (w, h) = (self.width as usize, self.height as usize);
        let (y, u, v) = buffer.data_mut();
        for row in 0..h {
            let from = &self.y[row * self.y_stride..][..w];
            y[row * sy as usize..][..w].copy_from_slice(from);
        }
        for row in 0..ch {
            let at = row * self.uv_stride;
            for col in 0..cw {
                let from = at + col * self.uv_pixel_stride;
                u[row * su as usize + col] = self.u[from];
                v[row * sv as usize + col] = self.v[from];
            }
        }
        buffer
    }
}

/// YUYV (4:2:2, two pixels in four bytes: Y U Y V) as I420, chroma taken
/// from the even rows.
pub fn yuyv_to_i420(data: &[u8], width: u32, height: u32, stride: usize) -> I420Buffer {
    let mut buffer = I420Buffer::new(width, height);
    let (sy, su, sv) = buffer.strides();
    let (y, u, v) = buffer.data_mut();
    let (w, h) = (width as usize, height as usize);
    for row in 0..h {
        let line = &data[row * stride..][..w * 2];
        let out = &mut y[row * sy as usize..][..w];
        for (x, px) in out.iter_mut().enumerate() {
            *px = line[x * 2];
        }
        if row % 2 == 0 {
            for col in 0..w / 2 {
                u[row / 2 * su as usize + col] = line[col * 4 + 1];
                v[row / 2 * sv as usize + col] = line[col * 4 + 3];
            }
        }
    }
    buffer
}

/// Greyscale, as infrared cameras send it, as I420.
pub fn grey_to_i420(data: &[u8], width: u32, height: u32, stride: usize) -> I420Buffer {
    let mut buffer = I420Buffer::new(width, height);
    let (sy, _, _) = buffer.strides();
    let (y, u, v) = buffer.data_mut();
    let w = width as usize;
    for row in 0..height as usize {
        y[row * sy as usize..][..w].copy_from_slice(&data[row * stride..][..w]);
    }
    u.fill(128);
    v.fill(128);
    buffer
}

/// RGBA as I420.
pub fn rgba_to_i420(rgba: &[u8], width: u32, height: u32) -> I420Buffer {
    let mut buffer = I420Buffer::new(width, height);
    let (sy, su, sv) = buffer.strides();
    let (y, u, v) = buffer.data_mut();
    livekit::webrtc::native::yuv_helper::abgr_to_i420(
        rgba,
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

/// What a camera can send.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum Encoding {
    Mjpeg,
    Yuyv,
    Nv12,
    Grey,
}

/// A size and rate a camera can send in.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub struct Mode {
    pub encoding: Encoding,
    pub width: u32,
    pub height: u32,
    pub fps: u32,
}

/// The mode to film in: the biggest up to 720p at a smooth rate, as
/// Discord sends, preferring pictures that needn't be unpacked.
pub fn choose(modes: &[Mode]) -> Option<Mode> {
    let fits = |m: &&Mode| m.width <= 1280 && m.height <= 720;
    let score = |m: &&Mode| (m.fps >= 24, m.width * m.height, m.encoding != Encoding::Mjpeg, m.fps);
    modes
        .iter()
        .filter(fits)
        .max_by_key(score)
        .or_else(|| modes.iter().min_by_key(|m| (m.width * m.height, u32::MAX - m.fps)))
        .copied()
}

#[cfg(target_os = "linux")]
pub use self::v4l2::{CameraDevice, Capturing, cameras, capture};

#[cfg(windows)]
#[path = "camera_windows.rs"]
mod msmf;
#[cfg(windows)]
pub use self::msmf::{CameraDevice, Capturing, cameras, capture};

#[cfg(target_os = "linux")]
mod v4l2 {
    use std::sync::Arc;
    use std::sync::atomic::{AtomicBool, Ordering};
    use std::thread::JoinHandle;
    use std::time::Duration;

    use livekit::webrtc::prelude::I420Buffer;
    use v4l::buffer::Type;
    use v4l::capability::Flags;
    use v4l::frameinterval::FrameIntervalEnum;
    use v4l::framesize::FrameSizeEnum;
    use v4l::io::traits::CaptureStream;
    use v4l::prelude::MmapStream;
    use v4l::video::Capture;
    use v4l::video::capture::Parameters;
    use v4l::{Device, Format, FourCC};

    use super::{Encoding, Feed, Mode};
    use crate::session::{Error, Result};

    /// A camera to pick.
    #[derive(Debug, Clone, PartialEq, Eq)]
    pub struct CameraDevice {
        /// Its device node, `/dev/video0`.
        pub id: String,
        pub name: String,
        /// A laptop's face-unlock camera, never picked by itself.
        pub infrared: bool,
    }

    fn encoding(fourcc: FourCC) -> Option<Encoding> {
        match &fourcc.repr {
            b"MJPG" => Some(Encoding::Mjpeg),
            b"YUYV" => Some(Encoding::Yuyv),
            b"NV12" => Some(Encoding::Nv12),
            b"GREY" => Some(Encoding::Grey),
            _ => None,
        }
    }

    fn fourcc(encoding: Encoding) -> FourCC {
        FourCC::new(match encoding {
            Encoding::Mjpeg => b"MJPG",
            Encoding::Yuyv => b"YUYV",
            Encoding::Nv12 => b"NV12",
            Encoding::Grey => b"GREY",
        })
    }

    /// Everything `device` can film in that we can read.
    fn modes(device: &Device) -> Vec<Mode> {
        let mut modes = Vec::new();
        for format in device.enum_formats().unwrap_or_default() {
            let Some(encoding) = encoding(format.fourcc) else { continue };
            for size in device.enum_framesizes(format.fourcc).unwrap_or_default() {
                let sizes: Vec<(u32, u32)> = match size.size {
                    FrameSizeEnum::Discrete(d) => vec![(d.width, d.height)],
                    // A range: the steps a call would use.
                    FrameSizeEnum::Stepwise(s) => [(1280, 720), (640, 480), (s.max_width, s.max_height)]
                        .into_iter()
                        .filter(|(w, h)| (s.min_width..=s.max_width).contains(w) && (s.min_height..=s.max_height).contains(h))
                        .collect(),
                };
                for (width, height) in sizes {
                    let fps = device
                        .enum_frameintervals(format.fourcc, width, height)
                        .unwrap_or_default()
                        .into_iter()
                        .map(|i| match i.interval {
                            FrameIntervalEnum::Discrete(f) => f.denominator / f.numerator.max(1),
                            FrameIntervalEnum::Stepwise(s) => s.min.denominator / s.min.numerator.max(1),
                        })
                        .max()
                        .unwrap_or(30);
                    modes.push(Mode { encoding, width, height, fps });
                }
            }
        }
        modes
    }

    /// What USB calls a camera: the driver's name is cut at 31 letters.
    fn name(path: &std::path::Path) -> Option<String> {
        let node = path.file_name()?.to_str()?;
        let device = std::path::Path::new("/sys/class/video4linux").join(node).join("device");
        [device.join("interface"), device.join("../product")]
            .iter()
            .filter_map(|p| std::fs::read_to_string(p).ok())
            .map(|n| n.trim().to_owned())
            .find(|n| !n.is_empty())
    }

    /// The cameras there are: every device that films in something we read,
    /// in the order the system numbers them.
    pub fn cameras() -> Vec<CameraDevice> {
        let mut cameras: Vec<CameraDevice> = Vec::new();
        for path in video_nodes() {
            let Ok(device) = Device::with_path(&path) else { continue };
            let Ok(caps) = device.query_caps() else { continue };
            if !caps.capabilities.contains(Flags::VIDEO_CAPTURE) {
                continue;
            }
            let modes = modes(&device);
            if modes.is_empty() {
                continue;
            }
            let mut name = name(&path).unwrap_or_else(|| caps.card.trim().to_owned());
            // Laptops' face-unlock cameras, grey only.
            let lower = name.to_lowercase();
            let infrared = infrared(&name, &modes);
            if infrared && !lower.contains("ir ") && !lower.contains("infrared") {
                name = format!("{name} (infrared)");
            }
            let taken = cameras.iter().filter(|c| c.name == name || c.name.starts_with(&format!("{name} ("))).count();
            if taken > 0 && !name.ends_with(')') {
                name = format!("{name} ({})", taken + 1);
            }
            cameras.push(CameraDevice { id: path.to_string_lossy().into_owned(), name, infrared });
        }
        cameras
    }

    /// /dev/video0, /dev/video1 and on, in order. v4l's own listing panics
    /// on a node named only "video", as a Sailfish phone has.
    fn video_nodes() -> Vec<std::path::PathBuf> {
        let Ok(dir) = std::fs::read_dir("/dev") else { return Vec::new() };
        let mut nodes: Vec<(u32, std::path::PathBuf)> = dir
            .flatten()
            .filter_map(|e| {
                let index = e.file_name().to_str()?.strip_prefix("video")?.parse().ok()?;
                Some((index, e.path()))
            })
            .collect();
        nodes.sort();
        nodes.into_iter().map(|(_, path)| path).collect()
    }

    /// Whether a camera is a laptop's face-unlock one: grey only, or named so.
    fn infrared(name: &str, modes: &[Mode]) -> bool {
        let lower = name.to_lowercase();
        modes.iter().all(|m| m.encoding == Encoding::Grey) || lower.contains("ir ") || lower.contains("infrared")
    }

    /// The camera to film with when none was chosen: the first in colour,
    /// as a laptop with two numbers its face-unlock camera first as often
    /// as not, and that one films nothing a call can use.
    fn default_camera() -> Option<String> {
        let cameras = cameras();
        cameras.iter().find(|c| !c.infrared).or(cameras.first()).map(|c| c.id.clone())
    }

    /// Filming: frames go to the feed until this is dropped.
    pub struct Capturing {
        stop: Arc<AtomicBool>,
        thread: Option<JoinHandle<()>>,
    }

    impl Drop for Capturing {
        fn drop(&mut self) {
            self.stop.store(true, Ordering::Relaxed);
            if let Some(thread) = self.thread.take() {
                let _ = thread.join();
            }
        }
    }

    /// Starts filming with the camera `id` (the first when `None`) into `feed`.
    pub fn capture(id: Option<&str>, feed: Feed) -> Result<Capturing> {
        let failed = |e: std::io::Error| Error::Media(format!("can't use the camera: {e}"));
        // One chosen that's gone (unplugged, or numbered anew) is as none.
        let path = match id.filter(|id| std::path::Path::new(id).exists()) {
            Some(id) => id.to_owned(),
            None => default_camera().ok_or_else(|| Error::Media("there's no camera".into()))?,
        };
        let device = Device::with_path(&path).map_err(failed)?;
        let mode = super::choose(&modes(&device)).ok_or_else(|| Error::Media("the camera sends nothing we read".into()))?;
        let format = device.set_format(&Format::new(mode.width, mode.height, fourcc(mode.encoding))).map_err(failed)?;
        let encoding = encoding(format.fourcc).ok_or_else(|| Error::Media("the camera changed its mind".into()))?;
        let _ = device.set_params(&Parameters::with_fps(mode.fps));
        tracing::info!(path, ?encoding, format.width, format.height, mode.fps, "camera on");

        let stop = Arc::new(AtomicBool::new(false));
        let stopping = stop.clone();
        // Opened here, so a busy camera says so at once.
        let mut stream = MmapStream::with_buffers(&device, Type::VideoCapture, 4).map_err(failed)?;
        stream.set_timeout(Duration::from_millis(500));
        let thread = std::thread::Builder::new()
            .name("camera".into())
            .spawn(move || {
                let _device = device;
                let (width, height, stride) = (format.width, format.height, format.stride as usize);
                let mut jpeg = vec![0u8; (width * height * 4) as usize];
                while !stopping.load(Ordering::Relaxed) {
                    let (data, meta) = match stream.next() {
                        Ok(next) => next,
                        Err(e) if e.kind() == std::io::ErrorKind::TimedOut => continue,
                        Err(e) => {
                            tracing::warn!("the camera stopped: {e}");
                            break;
                        }
                    };
                    let data = &data[..(meta.bytesused as usize).min(data.len())];
                    let buffer = match encoding {
                        Encoding::Yuyv => super::yuyv_to_i420(data, width, height, stride),
                        Encoding::Grey => super::grey_to_i420(data, width, height, stride),
                        Encoding::Nv12 => nv12(data, width, height, stride),
                        Encoding::Mjpeg => match decode_jpeg(data, &mut jpeg, width, height) {
                            Some(()) => super::rgba_to_i420(&jpeg, width, height),
                            // A torn frame, as cameras send now and then.
                            None => continue,
                        },
                    };
                    feed.push(super::frame(buffer, 0));
                }
            })
            .map_err(|e| Error::Media(format!("can't start the camera: {e}")))?;
        Ok(Capturing { stop, thread: Some(thread) })
    }

    fn nv12(data: &[u8], width: u32, height: u32, stride: usize) -> I420Buffer {
        let (y, uv) = data.split_at(stride * height as usize);
        super::Planes {
            width,
            height,
            y,
            y_stride: stride,
            u: uv,
            v: &uv[1..],
            uv_stride: stride,
            uv_pixel_stride: 2,
        }
        .to_i420()
    }

    fn decode_jpeg(data: &[u8], out: &mut [u8], width: u32, height: u32) -> Option<()> {
        use zune_jpeg::JpegDecoder;
        use zune_jpeg::zune_core::bytestream::ZCursor;
        use zune_jpeg::zune_core::colorspace::ColorSpace;
        use zune_jpeg::zune_core::options::DecoderOptions;

        let options = DecoderOptions::new_fast().jpeg_set_out_colorspace(ColorSpace::RGBA);
        let mut decoder = JpegDecoder::new_with_options(ZCursor::new(data), options);
        decoder.decode_headers().ok()?;
        let info = decoder.info()?;
        if (info.width as u32, info.height as u32) != (width, height) {
            return None;
        }
        decoder.decode_into(out).ok()
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn the_biggest_smooth_mode_up_to_720p_is_chosen() {
        let m = |encoding, width, height, fps| Mode { encoding, width, height, fps };
        // A laptop's webcam: unpacked pictures are slow when big.
        let webcam = [
            m(Encoding::Mjpeg, 1920, 1080, 30),
            m(Encoding::Mjpeg, 1280, 720, 30),
            m(Encoding::Mjpeg, 640, 480, 30),
            m(Encoding::Yuyv, 1920, 1080, 5),
            m(Encoding::Yuyv, 1280, 720, 10),
            m(Encoding::Yuyv, 640, 480, 30),
        ];
        assert_eq!(choose(&webcam), Some(m(Encoding::Mjpeg, 1280, 720, 30)));
        // As big either way: unpacked.
        let both = [m(Encoding::Mjpeg, 640, 480, 30), m(Encoding::Yuyv, 640, 480, 30)];
        assert_eq!(choose(&both), Some(m(Encoding::Yuyv, 640, 480, 30)));
        // Slow but all there is.
        assert_eq!(choose(&[m(Encoding::Grey, 640, 400, 15)]), Some(m(Encoding::Grey, 640, 400, 15)));
        // Only bigger than 720p: the smallest.
        let big = [m(Encoding::Mjpeg, 3840, 2160, 30), m(Encoding::Mjpeg, 1920, 1080, 30)];
        assert_eq!(choose(&big), Some(m(Encoding::Mjpeg, 1920, 1080, 30)));
        assert_eq!(choose(&[]), None);
    }

    fn red_rgba(width: u32, height: u32) -> Vec<u8> {
        [255u8, 0, 0, 255].repeat((width * height) as usize)
    }

    /// Roughly red, through YUV and back.
    fn is_red(frame: &Frame) -> bool {
        let [r, g, b, a] = frame.pixel(frame.width / 2, frame.height / 2);
        r > 230 && g < 30 && b < 30 && a == 255
    }

    #[test]
    fn pictures_from_cameras_become_frames_to_send_and_show() {
        let (w, h) = (6, 4);
        let i420 = rgba_to_i420(&red_rgba(w, h), w, h);
        let (y, u, v) = i420.data();
        let (y0, u0, v0) = (y[0], u[0], v[0]);
        assert!(is_red(&to_rgba(&VideoFrame::new(VideoRotation::VideoRotation0, i420))));

        // YUYV, with padding at the end of each row.
        let stride = (w * 2 + 4) as usize;
        let mut yuyv = vec![0u8; stride * h as usize];
        for row in yuyv.chunks_mut(stride) {
            for px in row[..(w * 2) as usize].chunks_mut(4) {
                px.copy_from_slice(&[y0, u0, y0, v0]);
            }
        }
        let frame = to_rgba(&VideoFrame::new(VideoRotation::VideoRotation90, yuyv_to_i420(&yuyv, w, h, stride)));
        assert!(is_red(&frame));
        assert_eq!((frame.width, frame.height, frame.rotation), (w, h, 90));

        // Android's YUV_420_888 with interleaved chroma, as most phones' is.
        let (cw, ch) = (w as usize / 2, h as usize / 2);
        let ys = vec![y0; w as usize * h as usize];
        let mut uv = Vec::new();
        for _ in 0..cw * ch {
            uv.extend([u0, v0]);
        }
        let planes = Planes {
            width: w,
            height: h,
            y: &ys,
            y_stride: w as usize,
            u: &uv,
            v: &uv[1..],
            uv_stride: w as usize,
            uv_pixel_stride: 2,
        };
        assert!(is_red(&to_rgba(&VideoFrame::new(VideoRotation::VideoRotation0, planes.to_i420()))));
        // And planar.
        let (us, vs) = (vec![u0; cw * ch], vec![v0; cw * ch]);
        let planes = Planes { u: &us, v: &vs, uv_stride: cw, uv_pixel_stride: 1, ..planes };
        assert!(is_red(&to_rgba(&VideoFrame::new(VideoRotation::VideoRotation0, planes.to_i420()))));

        // Grey: no colour at all.
        let grey = to_rgba(&VideoFrame::new(VideoRotation::VideoRotation0, grey_to_i420(&[128; 24], w, h, w as usize)));
        let [r, g, b, _] = grey.pixel(1, 1);
        assert!(r.abs_diff(g) < 3 && g.abs_diff(b) < 3, "{r} {g} {b}");
    }

    #[test]
    fn a_feed_goes_to_whatever_watches_it_until_it_stops() {
        let feed = Feed::default();
        let seen = Arc::new(Mutex::new(Vec::new()));
        let noting = seen.clone();
        let watch = feed.watch(move |f| noting.lock().unwrap().push(f.buffer.width()));
        let frame = |w| VideoFrame::new(VideoRotation::VideoRotation0, I420Buffer::new(w, 2));
        feed.push(frame(2));
        feed.push(frame(4));
        drop(watch);
        feed.push(frame(6));
        assert_eq!(*seen.lock().unwrap(), [2, 4]);
    }
}
