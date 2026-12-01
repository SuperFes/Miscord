//! Our camera: picking it, turning it on and off, and seeing ourselves.
//! It's sent in a call with
//! [crate::api::client::MiscordClient::set_camera]. On Android the
//! app's Camera2 code films and hands the frames in; these only show them.

use std::sync::Arc;
#[cfg(target_os = "linux")]
use std::sync::{LazyLock, Mutex};

use flutter_rust_bridge::frb;

use crate::api::calls::VideoSize;
use crate::frb_generated::StreamSink;
use crate::video::{Shown, CAMERA};

/// A camera to pick.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct CameraDevice {
    pub id: String,
    pub name: String,
}

/// Filming, on Linux: frames go to [CAMERA] until it's dropped.
#[cfg(target_os = "linux")]
static CAPTURING: LazyLock<Mutex<Option<miscord_core::camera::Capturing>>> = LazyLock::new(Default::default);

/// The cameras there are; on Android the app asks Camera2 instead.
pub async fn cameras() -> Vec<CameraDevice> {
    #[cfg(target_os = "linux")]
    {
        tokio::task::spawn_blocking(miscord_core::camera::cameras)
            .await
            .unwrap_or_default()
            .into_iter()
            .map(|c| CameraDevice { id: c.id, name: c.name })
            .collect()
    }
    #[cfg(not(target_os = "linux"))]
    Vec::new()
}

/// Starts filming with the camera `id` (the first when `None`), in place of
/// one filming already. On Android the app films; this does nothing.
pub async fn start_camera(id: Option<String>) -> anyhow::Result<()> {
    #[cfg(target_os = "linux")]
    {
        // The old one goes first: it might be the same camera.
        let old = CAPTURING.lock().unwrap().take();
        drop(old);
        let capturing =
            tokio::task::spawn_blocking(move || miscord_core::camera::capture(id.as_deref(), CAMERA.clone())).await??;
        *CAPTURING.lock().unwrap() = Some(capturing);
        Ok(())
    }
    #[cfg(target_os = "android")]
    {
        let _ = id;
        Ok(())
    }
    #[cfg(not(any(target_os = "linux", target_os = "android")))]
    {
        let _ = id;
        anyhow::bail!("Cameras aren't available on this device yet")
    }
}

/// Stops filming.
#[frb(sync)]
pub fn stop_camera() {
    #[cfg(target_os = "linux")]
    {
        let old = CAPTURING.lock().unwrap().take();
        drop(old);
    }
}

/// Shows our camera on `view`, as we see ourselves, replacing what it
/// showed. `sizes` hears its frames' size whenever it changes.
#[frb(sync)]
pub fn show_camera(view: u64, sizes: StreamSink<VideoSize>) {
    let Some(shown) = crate::video::get(view) else { return };
    shown.watching.lock().unwrap().take();
    let target = Arc::downgrade(&shown);
    let mut size: Option<VideoSize> = None;
    let watch = CAMERA.watch(move |frame| {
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
    *shown.watching.lock().unwrap() = Some(Shown::Camera(watch));
}
