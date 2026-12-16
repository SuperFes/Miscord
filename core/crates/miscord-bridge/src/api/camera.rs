//! Our camera: picking it, turning it on and off, and seeing ourselves.
//! It's sent in a call with
//! [crate::api::client::MiscordClient::set_camera]. On Android the
//! app's Camera2 code films and hands the frames in; these only show them.

#[cfg(any(target_os = "linux", windows))]
use std::sync::{LazyLock, Mutex};

use flutter_rust_bridge::frb;

use crate::api::calls::VideoSize;
use crate::frb_generated::StreamSink;
use crate::video::CAMERA;

/// A camera to pick.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct CameraDevice {
    pub id: String,
    pub name: String,
}

/// Filming, on Linux and Windows: frames go to [CAMERA] until it's dropped.
#[cfg(any(target_os = "linux", windows))]
static CAPTURING: LazyLock<Mutex<Option<miscord_core::camera::Capturing>>> = LazyLock::new(Default::default);

/// The cameras there are; on Android the app asks Camera2 instead.
pub async fn cameras() -> Vec<CameraDevice> {
    #[cfg(any(target_os = "linux", windows))]
    {
        tokio::task::spawn_blocking(miscord_core::camera::cameras)
            .await
            .unwrap_or_default()
            .into_iter()
            .map(|c| CameraDevice { id: c.id, name: c.name })
            .collect()
    }
    #[cfg(not(any(target_os = "linux", windows)))]
    Vec::new()
}

/// Starts filming with the camera `id` (the first when `None`), in place of
/// one filming already. On Android the app films; this does nothing.
pub async fn start_camera(id: Option<String>) -> anyhow::Result<()> {
    #[cfg(any(target_os = "linux", windows))]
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
    #[cfg(not(any(target_os = "linux", target_os = "android", windows)))]
    {
        let _ = id;
        anyhow::bail!("Cameras aren't available on this device yet")
    }
}

/// Stops filming.
#[frb(sync)]
pub fn stop_camera() {
    #[cfg(any(target_os = "linux", windows))]
    {
        let old = CAPTURING.lock().unwrap().take();
        drop(old);
    }
}

/// Shows our camera on `view`, as we see ourselves, replacing what it
/// showed. `sizes` hears its frames' size whenever it changes.
#[frb(sync)]
pub fn show_camera(view: u64, sizes: StreamSink<VideoSize>) {
    crate::video::show_own(&CAMERA, view, sizes);
}

/// What's put behind us on camera.
#[derive(Debug, Clone, PartialEq, Eq)]
pub enum CameraBackground {
    /// What's there, as it is.
    None,
    Blur,
    /// One of [camera_backgrounds], by name.
    BuiltIn { name: String },
    /// A picture of our own, from its file.
    Picture { path: String },
}

/// The pictures that come with Miscord, by name, for
/// [CameraBackground::BuiltIn].
#[frb(sync)]
pub fn camera_backgrounds() -> Vec<String> {
    miscord_core::camera_backdrop::BUILT_IN.iter().map(|n| n.to_string()).collect()
}

/// Puts `background` behind us on camera from the next frame, in what we
/// see and what the call gets.
pub async fn set_camera_background(background: CameraBackground) -> anyhow::Result<()> {
    use miscord_core::camera_backdrop::{Backdrop, built_in, picture};
    use std::sync::Arc;
    let backdrop = match background {
        CameraBackground::None => None,
        CameraBackground::Blur => Some(Backdrop::Blur),
        CameraBackground::BuiltIn { name } => Some(Backdrop::Picture(Arc::new(
            built_in(&name).ok_or_else(|| anyhow::anyhow!("There's no background called {name}"))?,
        ))),
        CameraBackground::Picture { path } => {
            let read = tokio::task::spawn_blocking(move || picture(std::path::Path::new(&path))).await??;
            Some(Backdrop::Picture(Arc::new(read)))
        }
    };
    CAMERA.set_backdrop(backdrop);
    Ok(())
}

/// A small picture of `background` as it looks, a PNG, for picking one.
pub async fn camera_background_preview(name: String) -> Option<Vec<u8>> {
    tokio::task::spawn_blocking(move || miscord_core::camera_backdrop::built_in_preview(&name))
        .await
        .ok()
        .flatten()
}
