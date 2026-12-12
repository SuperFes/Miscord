//! The API on Windows: the named pipe `\\.\pipe\miscord-api`, for this
//! user alone (and the system), never from another computer. One JSON
//! object a line each way:
//!
//! - a command, `{"call":"mute"}` or `{"call":"status","status":"dnd"}`,
//!   answered `{"ok":true}` or `{"ok":false,"error":"…"}`;
//! - `{"call":"state"}`, answered `{"ok":true,"state":{…}}`;
//! - `{"call":"watch"}`, answered `{"ok":true}` and then each event as it
//!   happens, `{"event":"muted"}`, until the pipe's closed.

use serde_json::{Value, json};
use tokio::io::{AsyncBufReadExt, AsyncReadExt, AsyncWrite, AsyncWriteExt, BufReader};
use tokio::net::windows::named_pipe::{NamedPipeServer, ServerOptions};
use tokio::sync::broadcast::error::RecvError;
use tokio::task::JoinSet;

use crate::desktop::{Command, PIPE, desktop};

/// The longest line read; commands are short.
const LINE_MAX: usize = 8 * 1024;

/// What one line asks for, answered.
pub fn answer(line: &str) -> (Value, bool) {
    let Ok(asked) = serde_json::from_str::<Value>(line) else {
        return (json!({"ok": false, "error": "not JSON"}), false);
    };
    match asked["call"].as_str() {
        Some("state") => (json!({"ok": true, "state": desktop().state()}), false),
        Some("watch") => (json!({"ok": true}), true),
        _ => match serde_json::from_value::<Command>(asked) {
            Ok(command) => match desktop().ask(command) {
                Ok(()) => (json!({"ok": true}), false),
                Err(e) => (json!({"ok": false, "error": e}), false),
            },
            Err(e) => (json!({"ok": false, "error": format!("no such call: {e}")}), false),
        },
    }
}

async fn write_line(out: &mut (impl AsyncWrite + Unpin), v: &Value) -> std::io::Result<()> {
    let mut line = v.to_string();
    line.push('\n');
    out.write_all(line.as_bytes()).await?;
    out.flush().await
}

async fn client(pipe: NamedPipeServer) -> std::io::Result<()> {
    let (read, mut write) = tokio::io::split(pipe);
    let mut lines = BufReader::new(read);
    let mut line = String::new();
    loop {
        line.clear();
        let mut limited = (&mut lines).take(LINE_MAX as u64);
        if limited.read_line(&mut line).await? == 0 {
            return Ok(());
        }
        let (reply, watching) = answer(line.trim());
        write_line(&mut write, &reply).await?;
        if watching {
            let mut events = desktop().events();
            loop {
                match events.recv().await {
                    Ok(event) => write_line(&mut write, &event.to_json()).await?,
                    Err(RecvError::Lagged(_)) => {}
                    Err(RecvError::Closed) => return Ok(()),
                }
            }
        }
    }
}

/// The pipe, for this user and the system alone: the default lets anyone
/// on the computer read it.
fn create(first: bool) -> std::io::Result<NamedPipeServer> {
    use windows::Win32::Foundation::{HLOCAL, LocalFree};
    use windows::Win32::Security::Authorization::{
        ConvertStringSecurityDescriptorToSecurityDescriptorW, SDDL_REVISION_1,
    };
    use windows::Win32::Security::{PSECURITY_DESCRIPTOR, SECURITY_ATTRIBUTES};
    use windows::core::w;

    let mut sd = PSECURITY_DESCRIPTOR::default();
    // Full control for the system and the pipe's owner (us); no one else.
    unsafe {
        ConvertStringSecurityDescriptorToSecurityDescriptorW(
            w!("D:P(A;;GA;;;SY)(A;;GA;;;OW)"),
            SDDL_REVISION_1,
            &mut sd,
            None,
        )
    }
    .map_err(std::io::Error::other)?;
    let mut attrs = SECURITY_ATTRIBUTES {
        nLength: size_of::<SECURITY_ATTRIBUTES>() as u32,
        lpSecurityDescriptor: sd.0,
        bInheritHandle: false.into(),
    };
    let made = unsafe {
        ServerOptions::new()
            .first_pipe_instance(first)
            .reject_remote_clients(true)
            .create_with_security_attributes_raw(PIPE, (&mut attrs as *mut SECURITY_ATTRIBUTES).cast())
    };
    unsafe {
        let _ = LocalFree(Some(HLOCAL(sd.0)));
    }
    made
}

/// Serves until dropped. With the pipe taken (another Miscord's), there's
/// nothing to do.
pub async fn serve() {
    let mut server = match create(true) {
        Ok(server) => server,
        Err(e) => {
            tracing::info!("desktop api: no pipe: {e}");
            return std::future::pending().await;
        }
    };
    let mut clients = JoinSet::new();
    loop {
        tokio::select! {
            got = server.connect() => {
                if let Err(e) = got {
                    tracing::debug!("desktop api: {e}");
                    tokio::time::sleep(std::time::Duration::from_secs(1)).await;
                    continue;
                }
                let next = match create(false) {
                    Ok(next) => next,
                    Err(e) => {
                        tracing::info!("desktop api: no pipe: {e}");
                        return std::future::pending().await;
                    }
                };
                let conn = std::mem::replace(&mut server, next);
                clients.spawn(async move {
                    if let Err(e) = client(conn).await {
                        tracing::debug!("desktop api: {e}");
                    }
                });
            }
            Some(_) = clients.join_next(), if !clients.is_empty() => {}
        }
    }
}
