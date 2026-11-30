//! What Miscord logs, while it's young: our own crates in detail, calls
//! and Matrix at their warnings, to stderr and, on desktop, to a file a
//! tester can send (`~/.local/state/miscord/miscord.log` on Linux).
//! `RUST_LOG` picks something else, as usual.

use std::path::PathBuf;

use tracing_subscriber::EnvFilter;
use tracing_subscriber::fmt::writer::MakeWriterExt;

const DEFAULT: &str = "warn,miscord_core=debug,miscord_bridge=debug,miscord_model=debug,livekit=info,matrix_sdk::widget=info";

/// Past this, the log starts over (the old one kept as `miscord.log.1`).
const MAX_LOG: u64 = 5 * 1024 * 1024;

pub(crate) fn start() {
    let filter = EnvFilter::try_from_default_env().unwrap_or_else(|_| EnvFilter::new(DEFAULT));
    let builder = tracing_subscriber::fmt().with_env_filter(filter).with_ansi(false);
    let _ = match log_file() {
        Some(file) => builder.with_writer(std::io::stderr.and(std::sync::Mutex::new(file))).try_init(),
        None => builder.with_writer(std::io::stderr).try_init(),
    };
    if let Some(path) = log_path() {
        tracing::info!(version = env!("CARGO_PKG_VERSION"), log = %path.display(), "Miscord starting");
    }
}

/// Where the log goes; none on Android, whose stderr is logcat's anyway.
pub(crate) fn log_path() -> Option<PathBuf> {
    if cfg!(target_os = "android") || cfg!(target_os = "ios") {
        return None;
    }
    let env = |key| std::env::var_os(key).map(PathBuf::from);
    let dir = if cfg!(windows) {
        env("LOCALAPPDATA")?.join("Miscord")
    } else if cfg!(target_os = "macos") {
        env("HOME")?.join("Library/Logs/Miscord")
    } else {
        env("XDG_STATE_HOME").or_else(|| env("HOME").map(|h| h.join(".local/state")))?.join("miscord")
    };
    Some(dir.join("miscord.log"))
}

fn log_file() -> Option<std::fs::File> {
    let path = log_path()?;
    std::fs::create_dir_all(path.parent()?).ok()?;
    if std::fs::metadata(&path).is_ok_and(|m| m.len() > MAX_LOG) {
        let _ = std::fs::rename(&path, path.with_extension("log.1"));
    }
    std::fs::OpenOptions::new().create(true).append(true).open(path).ok()
}
