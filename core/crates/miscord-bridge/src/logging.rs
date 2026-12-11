//! What Miscord logs, while it's young: our own crates in detail, calls
//! and Matrix at their warnings, to stderr and to a file a tester can send
//! (`~/.local/state/miscord/miscord.log` on Linux). Phones keep it in the
//! app's own folder, which the app names with [`use_dir`] once it starts.
//! Android sends nothing on stderr anywhere, so there it goes to logcat
//! instead, tagged `miscord`. The app's own lines (Flutter's debugPrint)
//! come here too, under `miscord_app`, with the app's version first.
//! `RUST_LOG` picks something else, as usual.

use std::io::Write;
use std::path::{Path, PathBuf};
use std::sync::Mutex;

use tracing_subscriber::EnvFilter;
use tracing_subscriber::fmt::writer::MakeWriterExt;

const DEFAULT: &str = "warn,miscord_app=info,miscord_core=debug,miscord_bridge=debug,miscord_model=debug,livekit=info,matrix_sdk::widget=info";

/// Past this, the log starts over (the old one kept as `miscord.log.1`).
const MAX_LOG: u64 = 5 * 1024 * 1024;

/// The log file, once there is one, and where it is.
static FILE: Mutex<Option<(PathBuf, std::fs::File)>> = Mutex::new(None);

/// Writes to the log file, when there's one yet.
struct ToFile;

impl Write for ToFile {
    fn write(&mut self, buf: &[u8]) -> std::io::Result<usize> {
        if let Some((_, file)) = FILE.lock().unwrap_or_else(|e| e.into_inner()).as_mut() {
            file.write_all(buf)?;
        }
        Ok(buf.len())
    }

    fn flush(&mut self) -> std::io::Result<()> {
        Ok(())
    }
}

pub(crate) fn start() {
    let filter = EnvFilter::try_from_default_env().unwrap_or_else(|_| EnvFilter::new(DEFAULT));
    let _ = tracing_subscriber::fmt()
        .with_env_filter(filter)
        .with_ansi(false)
        .with_writer(console.and(|| ToFile))
        .try_init();
    if let Some(dir) = desktop_dir() {
        use_dir(&dir);
    }
}

/// Where a log line shows as it happens: stderr, or logcat on Android.
#[cfg(not(target_os = "android"))]
fn console() -> std::io::Stderr {
    std::io::stderr()
}

#[cfg(target_os = "android")]
fn console() -> logcat::Logcat {
    logcat::Logcat
}

#[cfg(target_os = "android")]
mod logcat {
    use std::ffi::{CString, c_char, c_int};

    #[link(name = "log")]
    unsafe extern "C" {
        fn __android_log_write(priority: c_int, tag: *const c_char, text: *const c_char) -> c_int;
    }

    const INFO: c_int = 4;

    /// Writes each line to logcat; the formatter writes a whole event at once.
    pub(super) struct Logcat;

    impl std::io::Write for Logcat {
        fn write(&mut self, buf: &[u8]) -> std::io::Result<usize> {
            let text = String::from_utf8_lossy(buf);
            for line in text.lines().filter(|l| !l.is_empty()) {
                if let Ok(line) = CString::new(line.replace('\0', "")) {
                    // SAFETY: both are NUL-terminated strings that outlive the call.
                    unsafe { __android_log_write(INFO, c"miscord".as_ptr(), line.as_ptr()) };
                }
            }
            Ok(buf.len())
        }

        fn flush(&mut self) -> std::io::Result<()> {
            Ok(())
        }
    }
}

/// Logs to `miscord.log` in `dir` from now on, if it isn't already.
pub(crate) fn use_dir(dir: &Path) {
    let path = dir.join("miscord.log");
    {
        let mut file = FILE.lock().unwrap_or_else(|e| e.into_inner());
        if file.as_ref().is_some_and(|(p, _)| *p == path) {
            return;
        }
        match open(&path) {
            Some(f) => *file = Some((path.clone(), f)),
            None => return,
        }
    }
    // The app's version follows from the app (the crates' own is always 0.1.0).
    tracing::info!(log = %path.display(), "Miscord starting");
}

/// Where the log is being kept, once it is.
pub(crate) fn log_path() -> Option<PathBuf> {
    FILE.lock().unwrap_or_else(|e| e.into_inner()).as_ref().map(|(p, _)| p.clone())
}

/// Where desktops keep the log; phones say where with [`use_dir`].
fn desktop_dir() -> Option<PathBuf> {
    if cfg!(target_os = "android") || cfg!(target_os = "ios") {
        return None;
    }
    let env = |key| std::env::var_os(key).map(PathBuf::from);
    if cfg!(windows) {
        Some(env("LOCALAPPDATA")?.join("Miscord"))
    } else if cfg!(target_os = "macos") {
        Some(env("HOME")?.join("Library/Logs/Miscord"))
    } else {
        Some(env("XDG_STATE_HOME").or_else(|| env("HOME").map(|h| h.join(".local/state")))?.join("miscord"))
    }
}

fn open(path: &Path) -> Option<std::fs::File> {
    std::fs::create_dir_all(path.parent()?).ok()?;
    if std::fs::metadata(path).is_ok_and(|m| m.len() > MAX_LOG) {
        let _ = std::fs::rename(path, path.with_extension("log.1"));
    }
    std::fs::OpenOptions::new().create(true).append(true).open(path).ok()
}
