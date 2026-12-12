//! Awake during calls: the screen saver, screen lock and sleep held off
//! while we're in a call, as video players do. On Linux through the
//! desktop portal's Inhibit (idle and suspend), or else the older
//! org.freedesktop.ScreenSaver; both let go when our connection to the bus
//! closes. On Windows, SetThreadExecutionState from a thread of its own.

use crate::desktop::desktop;

#[cfg(target_os = "linux")]
mod hold {
    use std::collections::HashMap;

    use zbus::Connection;
    use zbus::zvariant::Value;

    /// Held until dropped: the bus connection the desktop knows it by.
    pub struct Hold(#[allow(dead_code)] Connection);

    const WHY: &str = "In a call";

    pub async fn hold() -> zbus::Result<Hold> {
        let conn = Connection::session().await?;
        // Idle (8) and suspend (4).
        let options: HashMap<&str, Value<'_>> = HashMap::from([("reason", Value::from(WHY))]);
        let portal = conn
            .call_method(
                Some("org.freedesktop.portal.Desktop"),
                "/org/freedesktop/portal/desktop",
                Some("org.freedesktop.portal.Inhibit"),
                "Inhibit",
                &("", 12u32, options),
            )
            .await;
        if let Err(e) = portal {
            tracing::debug!("awake: no portal ({e}), the screen saver instead");
            conn.call_method(
                Some("org.freedesktop.ScreenSaver"),
                "/org/freedesktop/ScreenSaver",
                Some("org.freedesktop.ScreenSaver"),
                "Inhibit",
                &("Miscord", WHY),
            )
            .await?;
        }
        Ok(Hold(conn))
    }
}

#[cfg(windows)]
mod hold {
    use windows::Win32::System::Power::{
        ES_CONTINUOUS, ES_DISPLAY_REQUIRED, ES_SYSTEM_REQUIRED, SetThreadExecutionState,
    };

    /// Held until dropped: the thread that asked, which lets go as it ends
    /// (what's asked is the asking thread's).
    pub struct Hold(#[allow(dead_code)] std::sync::mpsc::Sender<()>);

    pub async fn hold() -> std::io::Result<Hold> {
        let (tx, rx) = std::sync::mpsc::channel::<()>();
        std::thread::Builder::new().name("awake".into()).spawn(move || {
            unsafe { SetThreadExecutionState(ES_CONTINUOUS | ES_SYSTEM_REQUIRED | ES_DISPLAY_REQUIRED) };
            // Until the hold's dropped.
            let _ = rx.recv();
            unsafe { SetThreadExecutionState(ES_CONTINUOUS) };
        })?;
        Ok(Hold(tx))
    }
}

/// While `on`, holds the computer awake during every call; until dropped.
pub async fn run(on: bool) {
    #[cfg(any(target_os = "linux", windows))]
    if on {
        let mut states = desktop().watch_state();
        let mut held = None;
        loop {
            let in_call = states.borrow_and_update().in_call;
            if in_call && held.is_none() {
                match hold::hold().await {
                    Ok(h) => held = Some(h),
                    Err(e) => tracing::info!("awake: couldn't hold off the screen saver: {e}"),
                }
            } else if !in_call {
                held = None;
            }
            if states.changed().await.is_err() {
                break;
            }
        }
    }
    let _ = (on, desktop);
    std::future::pending::<()>().await
}
