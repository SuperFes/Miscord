//! Cameras on Windows, through Media Foundation: the video capture devices
//! listed, and one read with a source reader, asked for NV12 at the mode
//! [super::choose] picks (Windows unpacks MJPEG and converts YUY2 itself).

use std::sync::Arc;
use std::sync::atomic::{AtomicBool, Ordering};
use std::thread::JoinHandle;

use windows::Win32::Media::MediaFoundation::*;
use windows::Win32::System::Com::{COINIT_MULTITHREADED, CoInitializeEx, CoTaskMemFree, CoUninitialize};
use windows::core::{GUID, PWSTR};

use super::{Encoding, Feed, Mode};
use crate::session::{Error, Result};

/// A camera to pick.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct CameraDevice {
    /// Its symbolic link, as Windows names it for good.
    pub id: String,
    pub name: String,
    /// A face-unlock camera, never picked by itself.
    pub infrared: bool,
}

const VIDEO: u32 = MF_SOURCE_READER_FIRST_VIDEO_STREAM.0 as u32;

fn failed(what: &str, e: windows::core::Error) -> Error {
    Error::Media(format!("camera: {what}: {e}"))
}

/// COM and Media Foundation, started for this thread while it's held.
struct Started;

impl Started {
    fn new() -> Result<Self> {
        // SAFETY: plain calls, undone in Drop on the same thread.
        unsafe {
            let _ = CoInitializeEx(None, COINIT_MULTITHREADED);
            MFStartup(MF_VERSION, MFSTARTUP_NOSOCKET).map_err(|e| failed("Media Foundation", e))?;
        }
        Ok(Self)
    }
}

impl Drop for Started {
    fn drop(&mut self) {
        // SAFETY: as started in new().
        unsafe {
            let _ = MFShutdown();
            CoUninitialize();
        }
    }
}

/// The video capture devices, as activation objects.
fn activates() -> Result<Vec<IMFActivate>> {
    // SAFETY: Media Foundation's documented enumeration; the array it
    // allocates is freed here after its items are taken.
    unsafe {
        let mut attributes = None;
        MFCreateAttributes(&mut attributes, 1).map_err(|e| failed("attributes", e))?;
        let attributes = attributes.ok_or_else(|| Error::Media("camera: no attributes".into()))?;
        attributes
            .SetGUID(
                &MF_DEVSOURCE_ATTRIBUTE_SOURCE_TYPE,
                &MF_DEVSOURCE_ATTRIBUTE_SOURCE_TYPE_VIDCAP_GUID,
            )
            .map_err(|e| failed("attributes", e))?;
        let mut array: *mut Option<IMFActivate> = std::ptr::null_mut();
        let mut count = 0u32;
        MFEnumDeviceSources(&attributes, &mut array, &mut count).map_err(|e| failed("listing", e))?;
        let mut found = Vec::new();
        if !array.is_null() {
            for item in std::slice::from_raw_parts_mut(array, count as usize) {
                if let Some(activate) = item.take() {
                    found.push(activate);
                }
            }
            CoTaskMemFree(Some(array as *const _));
        }
        Ok(found)
    }
}

fn string(activate: &IMFActivate, key: &GUID) -> Option<String> {
    // SAFETY: the string is Media Foundation's, freed once copied.
    unsafe {
        let mut text = PWSTR::null();
        let mut length = 0u32;
        activate.GetAllocatedString(key, &mut text, &mut length).ok()?;
        let found = text.to_string().ok();
        CoTaskMemFree(Some(text.0 as *const _));
        found
    }
}

/// The cameras there are.
pub fn cameras() -> Vec<CameraDevice> {
    let Ok(_started) = Started::new() else {
        return Vec::new();
    };
    let Ok(activates) = activates() else { return Vec::new() };
    let mut cameras: Vec<CameraDevice> = Vec::new();
    for activate in &activates {
        let Some(id) = string(activate, &MF_DEVSOURCE_ATTRIBUTE_SOURCE_TYPE_VIDCAP_SYMBOLIC_LINK) else {
            continue;
        };
        let mut name = string(activate, &MF_DEVSOURCE_ATTRIBUTE_FRIENDLY_NAME).unwrap_or_else(|| "Camera".into());
        let lower = name.to_lowercase();
        let infrared = lower.contains("ir ") || lower.contains("infrared") || lower.ends_with(" ir");
        let taken = cameras
            .iter()
            .filter(|c| c.name == name || c.name.starts_with(&format!("{name} (")))
            .count();
        if taken > 0 {
            name = format!("{name} ({})", taken + 1);
        }
        cameras.push(CameraDevice { id, name, infrared });
    }
    cameras
}

/// The modes the camera's reader offers natively.
fn modes(reader: &IMFSourceReader) -> Vec<Mode> {
    let mut modes = Vec::new();
    for index in 0.. {
        // SAFETY: asks for native types until there are no more.
        let Ok(kind) = (unsafe { reader.GetNativeMediaType(VIDEO, index) }) else {
            break;
        };
        let encoding = match unsafe { kind.GetGUID(&MF_MT_SUBTYPE) } {
            Ok(g) if g == MFVideoFormat_NV12 => Encoding::Nv12,
            Ok(g) if g == MFVideoFormat_YUY2 => Encoding::Yuyv,
            Ok(g) if g == MFVideoFormat_MJPG => Encoding::Mjpeg,
            _ => continue,
        };
        let Ok(size) = (unsafe { kind.GetUINT64(&MF_MT_FRAME_SIZE) }) else {
            continue;
        };
        let (width, height) = ((size >> 32) as u32, size as u32);
        let fps = match unsafe { kind.GetUINT64(&MF_MT_FRAME_RATE) } {
            Ok(rate) if rate as u32 > 0 => ((rate >> 32) as u32) / (rate as u32),
            _ => 30,
        };
        modes.push(Mode {
            encoding,
            width,
            height,
            fps,
        });
    }
    modes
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

/// A reader for camera `id` (the first in colour when `None` or gone), set
/// to give NV12 at the mode chosen, and that mode's size.
fn open(id: Option<&str>) -> Result<(IMFSourceReader, u32, u32)> {
    let cameras = cameras();
    let wanted = id
        .and_then(|id| cameras.iter().find(|c| c.id == id))
        .or_else(|| cameras.iter().find(|c| !c.infrared))
        .or(cameras.first())
        .ok_or_else(|| Error::Media("there's no camera".into()))?
        .id
        .clone();
    let activate = activates()?
        .into_iter()
        .find(|a| string(a, &MF_DEVSOURCE_ATTRIBUTE_SOURCE_TYPE_VIDCAP_SYMBOLIC_LINK).as_deref() == Some(&wanted))
        .ok_or_else(|| Error::Media("the camera went away".into()))?;
    // SAFETY: Media Foundation's documented calls, on this thread's COM.
    unsafe {
        let source: IMFMediaSource = activate.ActivateObject().map_err(|e| failed("opening", e))?;
        let mut attributes = None;
        MFCreateAttributes(&mut attributes, 1).map_err(|e| failed("attributes", e))?;
        let attributes = attributes.ok_or_else(|| Error::Media("camera: no attributes".into()))?;
        // Lets the reader unpack and convert to the NV12 asked for.
        attributes
            .SetUINT32(&MF_SOURCE_READER_ENABLE_ADVANCED_VIDEO_PROCESSING, 1)
            .map_err(|e| failed("attributes", e))?;
        let reader = MFCreateSourceReaderFromMediaSource(&source, &attributes).map_err(|e| failed("a reader", e))?;
        let mode =
            super::choose(&modes(&reader)).ok_or_else(|| Error::Media("the camera sends nothing we read".into()))?;
        let wanted = MFCreateMediaType().map_err(|e| failed("a format", e))?;
        wanted
            .SetGUID(&MF_MT_MAJOR_TYPE, &MFMediaType_Video)
            .map_err(|e| failed("a format", e))?;
        wanted
            .SetGUID(&MF_MT_SUBTYPE, &MFVideoFormat_NV12)
            .map_err(|e| failed("a format", e))?;
        wanted
            .SetUINT64(
                &MF_MT_FRAME_SIZE,
                (u64::from(mode.width) << 32) | u64::from(mode.height),
            )
            .map_err(|e| failed("a format", e))?;
        wanted
            .SetUINT64(&MF_MT_FRAME_RATE, (u64::from(mode.fps) << 32) | 1)
            .map_err(|e| failed("a format", e))?;
        reader
            .SetCurrentMediaType(VIDEO, None, &wanted)
            .map_err(|e| failed("NV12", e))?;
        let current = reader.GetCurrentMediaType(VIDEO).map_err(|e| failed("its format", e))?;
        let size = current
            .GetUINT64(&MF_MT_FRAME_SIZE)
            .map_err(|e| failed("its size", e))?;
        let (width, height) = ((size >> 32) as u32, size as u32);
        tracing::info!(?mode.encoding, width, height, mode.fps, "camera on");
        Ok((reader, width, height))
    }
}

/// Starts filming with the camera `id` (the first when `None`) into `feed`.
pub fn capture(id: Option<&str>, feed: Feed) -> Result<Capturing> {
    let stop = Arc::new(AtomicBool::new(false));
    let stopping = stop.clone();
    let id = id.map(str::to_owned);
    let (opened, opening) = std::sync::mpsc::channel::<Result<()>>();
    let thread = std::thread::Builder::new()
        .name("camera".into())
        .spawn(move || {
            let started = match Started::new() {
                Ok(started) => started,
                Err(e) => {
                    let _ = opened.send(Err(e));
                    return;
                }
            };
            // Opened here, so a busy camera says so at once.
            let (reader, width, height) = match open(id.as_deref()) {
                Ok(open) => open,
                Err(e) => {
                    let _ = opened.send(Err(e));
                    return;
                }
            };
            let _ = opened.send(Ok(()));
            while !stopping.load(Ordering::Relaxed) {
                let mut flags = 0u32;
                let mut sample: Option<IMFSample> = None;
                // SAFETY: a synchronous read into locals.
                let read = unsafe { reader.ReadSample(VIDEO, 0, None, Some(&mut flags), None, Some(&mut sample)) };
                if let Err(e) = read {
                    tracing::warn!("the camera stopped: {e}");
                    break;
                }
                if flags & (MF_SOURCE_READERF_ENDOFSTREAM.0 as u32 | MF_SOURCE_READERF_ERROR.0 as u32) != 0 {
                    tracing::warn!(flags, "the camera stopped");
                    break;
                }
                let Some(sample) = sample else { continue };
                if let Some(buffer) = nv12(&sample, width, height) {
                    feed.push(super::frame(buffer, 0));
                }
            }
            drop(reader);
            drop(started);
        })
        .map_err(|e| Error::Media(format!("can't start the camera: {e}")))?;
    opening
        .recv()
        .map_err(|_| Error::Media("the camera's thread stopped".into()))??;
    Ok(Capturing {
        stop,
        thread: Some(thread),
    })
}

/// A sample's NV12 picture as I420.
fn nv12(sample: &IMFSample, width: u32, height: u32) -> Option<livekit::webrtc::prelude::I420Buffer> {
    // SAFETY: the buffer is locked while read, and unlocked after.
    unsafe {
        let buffer = sample.ConvertToContiguousBuffer().ok()?;
        let mut data: *mut u8 = std::ptr::null_mut();
        let mut length = 0u32;
        buffer.Lock(&mut data, None, Some(&mut length)).ok()?;
        let bytes = std::slice::from_raw_parts(data, length as usize);
        // Rows as wide as the picture, unless the buffer says it's padded.
        let stride = (length as usize * 2 / 3) / height as usize;
        let picture = if stride >= width as usize && bytes.len() >= stride * height as usize * 3 / 2 {
            let (y, uv) = bytes.split_at(stride * height as usize);
            Some(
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
                .to_i420(),
            )
        } else {
            None
        };
        let _ = buffer.Unlock();
        picture
    }
}
