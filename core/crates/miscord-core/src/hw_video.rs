//! What the graphics card can encode, for sending video on it rather than
//! the processor. On Linux, LiveKit's WebRTC encodes H.264 through VA-API
//! when the card has an H.264 encoder (AMD and Intel through Mesa); this
//! asks the same question it does, so a screen goes out as H.264 only where
//! the card makes it, and not in software, which VP9 beats.

use std::sync::OnceLock;

/// Whether the graphics card encodes H.264 for WebRTC here, asked once.
/// `MISCORD_SCREEN_CODEC=vp9` or `h264` says instead, for comparing.
pub fn h264_encoder() -> bool {
    static FOUND: OnceLock<bool> = OnceLock::new();
    *FOUND.get_or_init(|| match std::env::var("MISCORD_SCREEN_CODEC").as_deref() {
        Ok("h264") => true,
        Ok("vp9") => false,
        _ => {
            let found = probe();
            tracing::info!(found, "the graphics card's H.264 encoder");
            found
        }
    })
}

#[cfg(all(target_os = "linux", target_arch = "x86_64"))]
fn probe() -> bool {
    va::h264_encoder().unwrap_or(false)
}

#[cfg(not(all(target_os = "linux", target_arch = "x86_64")))]
fn probe() -> bool {
    false
}

/// libva, loaded only to ask, as WebRTC loads it only to use it.
#[cfg(all(target_os = "linux", target_arch = "x86_64"))]
mod va {
    use std::ffi::{c_int, c_void};
    use std::os::fd::AsRawFd;

    use libloading::{Library, Symbol};

    type Display = *mut c_void;
    const SUCCESS: c_int = 0;
    // va.h: VAProfileH264Main, High, ConstrainedBaseline; VAEntrypointEncSlice, EncSliceLP.
    const PROFILES: [c_int; 3] = [6, 7, 13];
    const ENCODES: [c_int; 2] = [6, 8];

    /// As LiveKit's `va_open_display_drm` and `check_h264_encoding_support`:
    /// the first render node that opens, initialises and has an H.264
    /// encode entry point.
    pub fn h264_encoder() -> Option<bool> {
        // SAFETY: libva's own C functions, called as va.h declares them, on
        // a display that's terminated before its device is closed.
        unsafe {
            let va = Library::new("libva.so.2").ok()?;
            let drm = Library::new("libva-drm.so.2").ok()?;
            let get_display: Symbol<unsafe extern "C" fn(c_int) -> Display> = drm.get(b"vaGetDisplayDRM").ok()?;
            let initialize: Symbol<unsafe extern "C" fn(Display, *mut c_int, *mut c_int) -> c_int> =
                va.get(b"vaInitialize").ok()?;
            let terminate: Symbol<unsafe extern "C" fn(Display) -> c_int> = va.get(b"vaTerminate").ok()?;
            let max_entrypoints: Symbol<unsafe extern "C" fn(Display) -> c_int> =
                va.get(b"vaMaxNumEntrypoints").ok()?;
            let entrypoints: Symbol<unsafe extern "C" fn(Display, c_int, *mut c_int, *mut c_int) -> c_int> =
                va.get(b"vaQueryConfigEntrypoints").ok()?;
            let quiet: Symbol<unsafe extern "C" fn(Display, *const c_void, *mut c_void) -> *const c_void> =
                va.get(b"vaSetInfoCallback").ok()?;
            let quiet_errors: Symbol<unsafe extern "C" fn(Display, *const c_void, *mut c_void) -> *const c_void> =
                va.get(b"vaSetErrorCallback").ok()?;
            for node in ["/dev/dri/renderD128", "/dev/dri/renderD129"] {
                let Ok(device) = std::fs::OpenOptions::new().read(true).write(true).open(node) else { continue };
                let display = get_display(device.as_raw_fd());
                if display.is_null() {
                    continue;
                }
                quiet(display, std::ptr::null(), std::ptr::null_mut());
                quiet_errors(display, std::ptr::null(), std::ptr::null_mut());
                let (mut major, mut minor) = (0, 0);
                let mut encodes = false;
                if initialize(display, &mut major, &mut minor) == SUCCESS {
                    let mut found = vec![0; max_entrypoints(display).max(1) as usize];
                    for profile in PROFILES {
                        let mut n = 0;
                        if entrypoints(display, profile, found.as_mut_ptr(), &mut n) == SUCCESS
                            && found[..n.clamp(0, found.len() as c_int) as usize].iter().any(|e| ENCODES.contains(e))
                        {
                            encodes = true;
                            break;
                        }
                    }
                }
                terminate(display);
                drop(device);
                if encodes {
                    return Some(true);
                }
            }
            Some(false)
        }
    }
}

#[cfg(test)]
mod tests {
    #[test]
    fn asking_never_fails() {
        // Whatever this computer has: an answer, not a crash.
        let _ = super::probe();
    }
}
