//! Video views: where a call's video is drawn, one per Flutter texture.
//!
//! The platform's side makes the texture and a view for it here, then Dart
//! says which video it shows ([crate::api::calls]). On Linux the texture
//! pulls the newest frame through [miscord_video_view_frame] when told one
//! is ready, as on Windows; on Android frames are drawn straight into the texture's
//! `Surface`.

use std::collections::HashMap;
use std::sync::atomic::{AtomicU64, Ordering};
use std::sync::{Arc, LazyLock, Mutex};

use miscord_core::call_video::{Frame, Watching};
use miscord_core::camera::{Feed, FeedWatch};

use crate::api::calls::VideoSize;
use crate::frb_generated::StreamSink;

/// Our camera's frames, wherever they come from: V4L2 on Linux, Camera2
/// on Android.
pub(crate) static CAMERA: LazyLock<Feed> = LazyLock::new(Feed::default);

/// Our screen's frames: WebRTC's capturer on Linux, MediaProjection on
/// Android.
pub(crate) static SCREEN: LazyLock<Feed> = LazyLock::new(Feed::default);

/// What a view shows.
pub(crate) enum Shown {
    /// A video in the call.
    Call(Watching),
    /// Our own camera or screen.
    Own(#[allow(dead_code)] FeedWatch),
}

/// Draws a frame into the platform's texture.
type Deliver = Box<dyn Fn(&Frame) + Send + Sync>;

pub(crate) struct View {
    /// The newest frame, for the texture to take.
    latest: Mutex<Option<Frame>>,
    /// The frame the texture was last given, kept while it copies it.
    shown: Mutex<Option<Frame>>,
    deliver: Mutex<Deliver>,
    /// The video it shows, until it's hidden.
    pub(crate) watching: Mutex<Option<Shown>>,
}

static VIEWS: LazyLock<Mutex<HashMap<u64, Arc<View>>>> = LazyLock::new(Default::default);
static NEXT: AtomicU64 = AtomicU64::new(1);

fn add(deliver: Deliver) -> u64 {
    let id = NEXT.fetch_add(1, Ordering::Relaxed);
    let view = View {
        latest: Mutex::new(None),
        shown: Mutex::new(None),
        deliver: Mutex::new(deliver),
        watching: Mutex::new(None),
    };
    VIEWS.lock().unwrap().insert(id, Arc::new(view));
    id
}

pub(crate) fn get(id: u64) -> Option<Arc<View>> {
    VIEWS.lock().unwrap().get(&id).cloned()
}

fn remove(id: u64) {
    // Dropped outside the lock: stopping the video can take a moment.
    let view = VIEWS.lock().unwrap().remove(&id);
    drop(view);
}

/// Every view stops showing the call's videos, as it ends.
pub(crate) fn hide_all() {
    let views: Vec<Arc<View>> = VIEWS.lock().unwrap().values().cloned().collect();
    for view in views {
        let mut watching = view.watching.lock().unwrap();
        if matches!(*watching, Some(Shown::Call(_))) {
            watching.take();
        }
    }
}

/// Shows `feed`, ours, on `view`, replacing what it showed. `sizes` hears
/// its frames' size whenever it changes.
pub(crate) fn show_own(feed: &Feed, view: u64, sizes: StreamSink<VideoSize>) {
    let Some(shown) = get(view) else { return };
    shown.watching.lock().unwrap().take();
    let target = Arc::downgrade(&shown);
    let mut size: Option<VideoSize> = None;
    let watch = feed.watch(move |frame| {
        let Some(view) = target.upgrade() else { return };
        let frame = miscord_core::camera::to_rgba(frame);
        let now = VideoSize {
            width: frame.width,
            height: frame.height,
            rotation: frame.rotation,
        };
        if size != Some(now) {
            size = Some(now);
            let _ = sizes.add(now);
        }
        view.frame(frame);
    });
    *shown.watching.lock().unwrap() = Some(Shown::Own(watch));
}

impl View {
    /// A new frame of the video it shows.
    pub(crate) fn frame(&self, frame: Frame) {
        // Kept first, so a texture told it's ready finds it.
        let mut latest = self.latest.lock().unwrap();
        let frame = latest.insert(frame);
        (self.deliver.lock().unwrap())(frame);
    }
}

/// The desktops and iOS: a view for a texture that calls `ready(user_data)`, from any
/// thread, when a frame is waiting; it takes it with [miscord_video_view_frame].
#[cfg(not(target_os = "android"))]
#[unsafe(no_mangle)]
pub extern "C" fn miscord_video_view_new(
    ready: extern "C" fn(*mut std::ffi::c_void),
    user_data: *mut std::ffi::c_void,
) -> u64 {
    struct Ready(extern "C" fn(*mut std::ffi::c_void), *mut std::ffi::c_void);
    // SAFETY: the texture owns `user_data` and keeps it alive until it
    // frees the view; `ready` may be called from any thread.
    unsafe impl Send for Ready {}
    unsafe impl Sync for Ready {}
    impl Ready {
        fn call(&self) {
            (self.0)(self.1)
        }
    }
    let ready = Ready(ready, user_data);
    add(Box::new(move |_| ready.call()))
}

/// The desktops and iOS: the newest frame of `view`, RGBA, valid until the next call or
/// until the view is freed. False when there's been none yet.
///
/// # Safety
/// The out pointers must be valid to write.
#[cfg(not(target_os = "android"))]
#[unsafe(no_mangle)]
pub unsafe extern "C" fn miscord_video_view_frame(
    view: u64,
    rgba: *mut *const u8,
    width: *mut u32,
    height: *mut u32,
) -> bool {
    let Some(view) = get(view) else { return false };
    let mut shown = view.shown.lock().unwrap();
    if let Some(latest) = view.latest.lock().unwrap().take() {
        *shown = Some(latest);
    }
    let Some(frame) = shown.as_ref() else { return false };
    // SAFETY: the caller's pointers; the frame stays in `shown` until the
    // next call replaces it.
    unsafe {
        *rgba = frame.rgba.as_ptr();
        *width = frame.width;
        *height = frame.height;
    }
    true
}

/// The desktops and iOS: the texture is gone; nothing will call `ready` after this.
#[cfg(not(target_os = "android"))]
#[unsafe(no_mangle)]
pub extern "C" fn miscord_video_view_free(view: u64) {
    remove(view);
}

/// A picture from Sailfish's camera, filmed by its runner through GStreamer
/// (app/sailfish/runner/camera.h): Y, then U and V `uv_pixel_stride` apart
/// (2 where they're interleaved), to be turned `rotation` degrees clockwise.
///
/// # Safety
/// Each plane pointer is valid for its length, for this call.
#[cfg(target_os = "linux")]
#[unsafe(no_mangle)]
#[allow(clippy::too_many_arguments)]
pub unsafe extern "C" fn miscord_camera_frame(
    width: u32,
    height: u32,
    y: *const u8,
    y_len: usize,
    y_stride: usize,
    u: *const u8,
    u_len: usize,
    v: *const u8,
    v_len: usize,
    uv_stride: usize,
    uv_pixel_stride: usize,
    rotation: u32,
) {
    if y.is_null() || u.is_null() || v.is_null() || width == 0 || height == 0 {
        return;
    }
    // SAFETY: the caller's promise above.
    let (y, u, v) = unsafe {
        use std::slice::from_raw_parts;
        (from_raw_parts(y, y_len), from_raw_parts(u, u_len), from_raw_parts(v, v_len))
    };
    let planes = miscord_core::camera::Planes { width, height, y, y_stride, u, v, uv_stride, uv_pixel_stride };
    CAMERA.push(miscord_core::camera::frame(planes.to_i420(), rotation));
}

#[cfg(target_os = "android")]
mod android {
    use std::ffi::c_void;

    use jni::objects::JObject;
    use jni::sys::jlong;
    use jni::EnvUnowned;
    use miscord_core::call_video::Frame;

    #[repr(C)]
    struct ANativeWindowBuffer {
        width: i32,
        height: i32,
        stride: i32,
        format: i32,
        bits: *mut c_void,
        reserved: [u32; 6],
    }

    const WINDOW_FORMAT_RGBA_8888: i32 = 1;

    #[link(name = "android")]
    unsafe extern "C" {
        fn ANativeWindow_fromSurface(env: *mut jni::sys::JNIEnv, surface: jni::sys::jobject) -> *mut c_void;
        fn ANativeWindow_release(window: *mut c_void);
        fn ANativeWindow_setBuffersGeometry(window: *mut c_void, width: i32, height: i32, format: i32) -> i32;
        fn ANativeWindow_lock(window: *mut c_void, buffer: *mut ANativeWindowBuffer, dirty: *mut c_void) -> i32;
        fn ANativeWindow_unlockAndPost(window: *mut c_void) -> i32;
    }

    /// A texture's `Surface`, held until it's replaced or the view goes.
    struct Window(*mut c_void);

    // SAFETY: ANativeWindow is reference counted and safe to use from any
    // thread; it's only drawn into under the view's lock.
    unsafe impl Send for Window {}
    unsafe impl Sync for Window {}

    impl Drop for Window {
        fn drop(&mut self) {
            // SAFETY: ours, from ANativeWindow_fromSurface.
            unsafe { ANativeWindow_release(self.0) }
        }
    }

    impl Window {
        fn draw(&self, frame: &Frame) {
            let (width, height) = (frame.width as i32, frame.height as i32);
            // SAFETY: a live window; the buffer is written within its
            // stride and size, then posted.
            unsafe {
                if ANativeWindow_setBuffersGeometry(self.0, width, height, WINDOW_FORMAT_RGBA_8888) != 0 {
                    return;
                }
                let mut buffer = std::mem::zeroed::<ANativeWindowBuffer>();
                if ANativeWindow_lock(self.0, &mut buffer, std::ptr::null_mut()) != 0 {
                    return;
                }
                let rows = height.min(buffer.height) as usize;
                let row = (width.min(buffer.width) * 4) as usize;
                let stride = (buffer.stride * 4) as usize;
                let bits = buffer.bits.cast::<u8>();
                for y in 0..rows {
                    let from = &frame.rgba[y * frame.width as usize * 4..][..row];
                    std::ptr::copy_nonoverlapping(from.as_ptr(), bits.add(y * stride), row);
                }
                ANativeWindow_unlockAndPost(self.0);
            }
        }
    }

    /// `VideoViews.attach(view, surface)`: draws `view` (a new one when 0)
    /// into `surface` from now on, as a texture's surface is made or remade.
    #[unsafe(no_mangle)]
    pub extern "system" fn Java_app_miscord_miscord_VideoViews_attach<'caller>(
        env: EnvUnowned<'caller>,
        _class: JObject<'caller>,
        view: jlong,
        surface: JObject<'caller>,
    ) -> jlong {
        // SAFETY: a Surface from the caller, on its JNI thread.
        let window = unsafe { ANativeWindow_fromSurface(env.as_raw(), surface.as_raw()) };
        if window.is_null() {
            return 0;
        }
        let window = Window(window);
        let deliver: super::Deliver = Box::new(move |frame| window.draw(frame));
        match super::get(view as u64) {
            Some(existing) => {
                *existing.deliver.lock().unwrap() = deliver;
                // Redrawn at once, so a remade surface isn't blank until the next frame.
                if let Some(frame) = existing.latest.lock().unwrap().as_ref() {
                    (existing.deliver.lock().unwrap())(frame);
                }
                view
            }
            None => super::add(deliver) as jlong,
        }
    }

    /// `VideoViews.pause(view)`: its surface is going, as Miscord goes to
    /// the background; nothing is drawn until it's attached again.
    #[unsafe(no_mangle)]
    pub extern "system" fn Java_app_miscord_miscord_VideoViews_pause<'caller>(
        _env: EnvUnowned<'caller>,
        _class: JObject<'caller>,
        view: jlong,
    ) {
        if let Some(view) = super::get(view as u64) {
            *view.deliver.lock().unwrap() = Box::new(|_| {});
        }
    }

    /// `Cameras.frame(...)`: a picture from Camera2's ImageReader, in
    /// YUV_420_888's three planes, to be turned `rotation` degrees clockwise.
    #[unsafe(no_mangle)]
    #[allow(clippy::too_many_arguments)]
    pub extern "system" fn Java_app_miscord_miscord_Cameras_frame<'caller>(
        env: EnvUnowned<'caller>,
        _class: JObject<'caller>,
        width: jni::sys::jint,
        height: jni::sys::jint,
        y: JObject<'caller>,
        y_stride: jni::sys::jint,
        u: JObject<'caller>,
        v: JObject<'caller>,
        uv_stride: jni::sys::jint,
        uv_pixel_stride: jni::sys::jint,
        rotation: jni::sys::jint,
    ) {
        let raw = env.as_raw();
        // SAFETY: direct ByteBuffers from the Image, valid for this call.
        let plane = |buffer: &JObject| unsafe {
            let functions = &**raw;
            let address = (functions.v1_4.GetDirectBufferAddress)(raw, buffer.as_raw());
            let len = (functions.v1_4.GetDirectBufferCapacity)(raw, buffer.as_raw());
            if address.is_null() || len <= 0 {
                None
            } else {
                Some(std::slice::from_raw_parts(address.cast::<u8>(), len as usize))
            }
        };
        let (Some(y), Some(u), Some(v)) = (plane(&y), plane(&u), plane(&v)) else { return };
        let planes = miscord_core::camera::Planes {
            width: width as u32,
            height: height as u32,
            y,
            y_stride: y_stride as usize,
            u,
            v,
            uv_stride: uv_stride as usize,
            uv_pixel_stride: uv_pixel_stride as usize,
        };
        super::CAMERA.push(miscord_core::camera::frame(planes.to_i420(), rotation as u32));
    }

    /// The screen's latest frame, pushed again while the screen is still:
    /// Android only sends frames when something changes.
    static LAST_SCREEN: std::sync::Mutex<Option<miscord_core::camera::CameraFrame>> = std::sync::Mutex::new(None);

    /// `ScreenCapture.frame(...)`: a picture from MediaProjection's
    /// ImageReader, RGBA, rows `stride` bytes apart.
    #[unsafe(no_mangle)]
    pub extern "system" fn Java_app_miscord_miscord_ScreenCapture_frame<'caller>(
        env: EnvUnowned<'caller>,
        _class: JObject<'caller>,
        width: jni::sys::jint,
        height: jni::sys::jint,
        rgba: JObject<'caller>,
        stride: jni::sys::jint,
    ) {
        let raw = env.as_raw();
        // SAFETY: a direct ByteBuffer from the Image, valid for this call.
        let data = unsafe {
            let functions = &**raw;
            let address = (functions.v1_4.GetDirectBufferAddress)(raw, rgba.as_raw());
            let len = (functions.v1_4.GetDirectBufferCapacity)(raw, rgba.as_raw());
            if address.is_null() || len <= 0 {
                return;
            }
            std::slice::from_raw_parts(address.cast::<u8>(), len as usize)
        };
        let (width, height, stride) = (width as u32, height as u32, stride as u32);
        // The last row needn't be padded out to the stride.
        if width == 0 || height == 0 || data.len() < (stride * (height - 1) + width * 4) as usize {
            return;
        }
        use miscord_core::screen::{to_i420, Order};
        let frame = miscord_core::camera::frame(to_i420(data, width, height, stride, Order::Rgba), 0);
        super::SCREEN.push_ref(&frame);
        *LAST_SCREEN.lock().unwrap() = Some(frame);
    }

    /// `ScreenCapture.repeat()`: nothing's changed for a while; the last
    /// frame again.
    #[unsafe(no_mangle)]
    pub extern "system" fn Java_app_miscord_miscord_ScreenCapture_repeat<'caller>(
        _env: EnvUnowned<'caller>,
        _class: JObject<'caller>,
    ) {
        if let Some(frame) = LAST_SCREEN.lock().unwrap().as_ref() {
            super::SCREEN.push_ref(frame);
        }
    }

    /// `ScreenCapture.forget()`: capturing stopped.
    #[unsafe(no_mangle)]
    pub extern "system" fn Java_app_miscord_miscord_ScreenCapture_forget<'caller>(
        _env: EnvUnowned<'caller>,
        _class: JObject<'caller>,
    ) {
        LAST_SCREEN.lock().unwrap().take();
    }

    /// `VideoViews.detach(view)`: the texture is gone.
    #[unsafe(no_mangle)]
    pub extern "system" fn Java_app_miscord_miscord_VideoViews_detach<'caller>(
        _env: EnvUnowned<'caller>,
        _class: JObject<'caller>,
        view: jlong,
    ) {
        super::remove(view as u64);
    }
}

#[cfg(all(test, target_os = "linux"))]
mod tests {
    use std::sync::atomic::AtomicUsize;

    use super::*;

    static READY: AtomicUsize = AtomicUsize::new(0);

    extern "C" fn ready(data: *mut std::ffi::c_void) {
        assert_eq!(data as usize, 42);
        READY.fetch_add(1, Ordering::SeqCst);
    }

    #[test]
    fn a_texture_is_told_of_frames_and_takes_the_newest() {
        let id = miscord_video_view_new(ready, 42 as *mut _);
        let (mut rgba, mut width, mut height) = (std::ptr::null(), 0u32, 0u32);
        // SAFETY: valid out pointers throughout.
        assert!(!unsafe { miscord_video_view_frame(id, &mut rgba, &mut width, &mut height) }, "none yet");

        let frame = |shade: u8| Frame { width: 2, height: 1, rotation: 0, rgba: vec![shade; 8] };
        let view = get(id).unwrap();
        view.frame(frame(1));
        view.frame(frame(9));
        assert_eq!(READY.load(Ordering::SeqCst), 2);
        assert!(unsafe { miscord_video_view_frame(id, &mut rgba, &mut width, &mut height) });
        assert_eq!((width, height), (2, 1));
        assert_eq!(unsafe { std::slice::from_raw_parts(rgba, 8) }, [9; 8], "the newest");
        // Nothing new: the same frame again, still valid.
        assert!(unsafe { miscord_video_view_frame(id, &mut rgba, &mut width, &mut height) });
        assert_eq!(unsafe { *rgba }, 9);

        miscord_video_view_free(id);
        assert!(get(id).is_none());
        assert!(!unsafe { miscord_video_view_frame(id, &mut rgba, &mut width, &mut height) });
    }
}
